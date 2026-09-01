"""Extração da API pública do Banco Central do Brasil (SGS) para o Bronze.

Terceira fonte do pipeline (cobre o diferencial "integração de múltiplos
serviços e APIs"). Usa o SGS (Sistema Gerenciador de Séries Temporais),
gratuito e sem autenticação, consultando por intervalo de datas:

    https://api.bcb.gov.br/dados/serie/bcdata.sgs.{codigo}/dados?formato=json&dataInicial=..&dataFinal=..

O SGS rejeita (HTTP 406) janelas maiores que ~10 anos em séries diárias.

Séries extraídas (câmbio de venda, diário):
    - usd_brl -> código 1
    - eur_brl -> código 21619

Dois modos:
  - incremental (padrão): de START_DATE até hoje, filtrado pelo watermark
    (a coluna `data`). Rodar de novo no mesmo dia não traz linha nova.
  - backfill (`--start`): baixa a janela inteira [--start, --end], NÃO usa
    nem move o watermark (é carga histórica pontual).

Executar a partir da raiz do projeto:
    python -m ingestion.extract_bcb_api_to_bronze
    python -m ingestion.extract_bcb_api_to_bronze --start 01/01/2011 --end 31/12/2014
"""
from __future__ import annotations

import argparse
import logging
from datetime import date, datetime

import pandas as pd
import requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

from ingestion.common.config import bronze_object_name
from ingestion.common.minio_client import get_client, upload_dataframe_parquet
from ingestion.common.watermark_store import read_watermark, write_watermark

logging.basicConfig(
    level=logging.INFO, format="%(asctime)s %(levelname)-7s %(message)s"
)
log = logging.getLogger("extract_bcb_api")

SOURCE = "api_bcb"
BASE_URL = (
    "https://api.bcb.gov.br/dados/serie/bcdata.sgs.{code}/dados"
    "?formato=json&dataInicial={inicio}&dataFinal={fim}"
)
START_DATE = "01/01/2020"  # janela < 10 anos: o SGS rejeita intervalos maiores
TIMEOUT = 30

SERIES: dict[str, int] = {
    "usd_brl": 1,
    "eur_brl": 21619,
}


def _fmt(d: str) -> str:
    """Valida/normaliza uma data dd/mm/yyyy."""
    return datetime.strptime(d, "%d/%m/%Y").strftime("%d/%m/%Y")


def _session_with_retry() -> requests.Session:
    """
    Retry com backoff exponencial pra falha transitoria de rede (ex: o
    RemoteDisconnected que ja apareceu num run real). status_forcelist
    cobre erro do SERVIDOR (5xx) -- nao inclui 4xx de proposito: um 406
    da API do BCB (janela > ~10 anos) e erro de USO, retentar nao muda
    nada, so atrasa a falha que precisa ser corrigida no codigo, nao
    no retry.
    """
    session = requests.Session()
    retry = Retry(
        total=3,
        backoff_factor=1,  # espera 1s, 2s, 4s entre tentativas
        status_forcelist=[500, 502, 503, 504],
        allowed_methods=["GET"],
    )
    session.mount("https://", HTTPAdapter(max_retries=retry))
    return session


_SESSION = _session_with_retry()


def fetch_series(code: int, inicio: str, fim: str) -> pd.DataFrame:
    url = BASE_URL.format(code=code, inicio=inicio, fim=fim)
    resp = _SESSION.get(url, timeout=TIMEOUT, headers={"User-Agent": "data-eng-portfolio/0.1"})
    resp.raise_for_status()
    payload = resp.json()  # [{"data": "dd/mm/aaaa", "valor": "5.1234"}, ...]

    df = pd.DataFrame(payload)
    df["data"] = pd.to_datetime(df["data"], format="%d/%m/%Y")
    df["valor"] = pd.to_numeric(df["valor"])
    return df.sort_values("data").reset_index(drop=True)


def extract_series(
    minio, name: str, code: int, inicio: str, fim: str, *, use_watermark: bool
) -> int:
    wm_key = f"{SOURCE}/{name}"
    last_wm = read_watermark(wm_key) if use_watermark else None

    df = fetch_series(code, inicio, fim)
    if last_wm:
        df = df[df["data"] > pd.Timestamp(last_wm)]

    rows = len(df)
    if rows == 0:
        log.info("%-10s  0 observações novas (wm=%s)", name, last_wm)
        return 0

    df = df.assign(serie=name, codigo_sgs=code)
    obj = bronze_object_name(SOURCE, name)
    size = upload_dataframe_parquet(minio, df, obj)
    log.info(
        "%-10s  %4d observações [%s..%s] -> s3://bronze/%s  (%d KB)",
        name, rows, inicio, fim, obj, size // 1024,
    )

    if use_watermark:
        write_watermark(wm_key, df["data"].max().isoformat())
        log.info("%-10s  watermark -> %s", name, df["data"].max().date().isoformat())
    return rows


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--start", metavar="dd/mm/yyyy",
                        help="modo backfill: baixa a janela inteira, sem watermark")
    parser.add_argument("--end", metavar="dd/mm/yyyy",
                        help="fim da janela (default: hoje)")
    args = parser.parse_args(argv)

    backfill = args.start is not None
    inicio = _fmt(args.start) if args.start else START_DATE
    fim = _fmt(args.end) if args.end else date.today().strftime("%d/%m/%Y")
    log.info("modo=%s  janela=%s..%s", "backfill" if backfill else "incremental", inicio, fim)

    minio = get_client()
    summary: dict[str, int] = {}
    for name, code in SERIES.items():
        summary[name] = extract_series(
            minio, name, code, inicio, fim, use_watermark=not backfill
        )

    total = sum(summary.values())
    log.info("=== resumo api_bcb -> bronze ===")
    for name, n in summary.items():
        log.info("  %-10s %5d", name, n)
    log.info("  %-10s %5d", "TOTAL", total)


if __name__ == "__main__":
    main()
