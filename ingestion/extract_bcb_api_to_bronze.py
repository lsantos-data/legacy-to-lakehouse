"""Extração da API pública do Banco Central do Brasil (SGS) para o Bronze.

Terceira fonte do pipeline (cobre o diferencial "integração de múltiplos
serviços e APIs"). Usa o SGS (Sistema Gerenciador de Séries Temporais),
gratuito e sem autenticação:

    https://api.bcb.gov.br/dados/serie/bcdata.sgs.{codigo}/dados/ultimos/{n}?formato=json

O SGS limita a janela de `ultimos/N` (N grande devolve HTTP 400), então
aqui a consulta é por intervalo de datas: de START_DATE até hoje.

Séries extraídas (câmbio de venda, diário):
    - usd_brl -> código 1
    - eur_brl -> código 21619

Incremental: watermark na coluna de data da série. Rodar de novo no mesmo
dia não traz linha nova.

Executar a partir da raiz do projeto:
    python -m ingestion.extract_bcb_api_to_bronze
"""
from __future__ import annotations

import logging
from datetime import date

import pandas as pd
import requests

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
START_DATE = "01/01/2020"  # janela < 10 anos: o SGS rejeita intervalos maiores em séries diárias
TIMEOUT = 30

SERIES: dict[str, int] = {
    "usd_brl": 1,
    "eur_brl": 21619,
}


def fetch_series(code: int) -> pd.DataFrame:
    url = BASE_URL.format(
        code=code, inicio=START_DATE, fim=date.today().strftime("%d/%m/%Y")
    )
    resp = requests.get(url, timeout=TIMEOUT, headers={"User-Agent": "data-eng-portfolio/0.1"})
    resp.raise_for_status()
    payload = resp.json()  # [{"data": "dd/mm/aaaa", "valor": "5.1234"}, ...]

    df = pd.DataFrame(payload)
    df["data"] = pd.to_datetime(df["data"], format="%d/%m/%Y")
    df["valor"] = pd.to_numeric(df["valor"])
    return df.sort_values("data").reset_index(drop=True)


def extract_series(minio, name: str, code: int) -> int:
    wm_key = f"{SOURCE}/{name}"
    last_wm = read_watermark(wm_key)

    df = fetch_series(code)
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
        "%-10s  %4d observações -> s3://bronze/%s  (%d KB)",
        name,
        rows,
        obj,
        size // 1024,
    )

    write_watermark(wm_key, df["data"].max().isoformat())
    log.info("%-10s  watermark -> %s", name, df["data"].max().date().isoformat())
    return rows


def main() -> None:
    minio = get_client()
    summary: dict[str, int] = {}
    for name, code in SERIES.items():
        summary[name] = extract_series(minio, name, code)

    total = sum(summary.values())
    log.info("=== resumo api_bcb -> bronze ===")
    for name, n in summary.items():
        log.info("  %-10s %5d", name, n)
    log.info("  %-10s %5d", "TOTAL", total)


if __name__ == "__main__":
    main()
