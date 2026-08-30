"""Extração incremental do SQL Server (AdventureWorks2022) para o Bronze.

Escopo: só as 7 tabelas listadas em TABLES (não o AdventureWorks inteiro).
Cada tabela é extraída de forma incremental por `ModifiedDate`: na 1ª execução
vem tudo e o watermark é gravado; nas seguintes só vêm linhas com
`ModifiedDate > watermark`.

Executar a partir da raiz do projeto:
    python -m ingestion.extract_sqlserver_to_bronze                 # todas
    python -m ingestion.extract_sqlserver_to_bronze --table Person.EmailAddress
"""
from __future__ import annotations

import argparse
import logging
from dataclasses import dataclass
from datetime import datetime

import pandas as pd
from sqlalchemy import create_engine, text

from ingestion.common.config import MSSQLConfig, bronze_object_name
from ingestion.common.minio_client import get_client, upload_dataframe_parquet
from ingestion.common.watermark_store import read_watermark, write_watermark

logging.basicConfig(
    level=logging.INFO, format="%(asctime)s %(levelname)-7s %(message)s"
)
log = logging.getLogger("extract_sqlserver")

SOURCE = "sqlserver"


@dataclass(frozen=True)
class TableSpec:
    schema: str
    name: str
    watermark_column: str | None = "ModifiedDate"

    @property
    def qualified(self) -> str:
        return f"{self.schema}.{self.name}"

    @property
    def bronze_table(self) -> str:
        return f"{self.schema}_{self.name}".lower()


TABLES: list[TableSpec] = [
    TableSpec("Sales", "SalesOrderHeader"),
    TableSpec("Sales", "SalesOrderDetail"),
    TableSpec("Sales", "Customer"),
    TableSpec("Person", "EmailAddress"),  # PII -> alvo da fase de governança
    TableSpec("Production", "Product"),
    TableSpec("Person", "Person"),
    TableSpec("Sales", "SalesPerson"),  # dim de vendedor (fase 10 — mart de ano fiscal)
]


def extract_table(engine, minio, spec: TableSpec) -> int:
    wm_key = f"{SOURCE}/{spec.bronze_table}"
    last_wm = read_watermark(wm_key) if spec.watermark_column else None

    query = f"SELECT * FROM {spec.qualified}"
    params: dict[str, object] = {}
    if spec.watermark_column and last_wm:
        query += f" WHERE [{spec.watermark_column}] > :wm"
        # bind como datetime real: string ISO com 'T'/microssegundos não
        # converte implicitamente para o tipo `datetime` do SQL Server
        params["wm"] = datetime.fromisoformat(last_wm)

    df = pd.read_sql(text(query), engine, params=params)
    rows = len(df)

    if rows == 0:
        log.info("%-26s  0 linhas novas (incremental, wm=%s)", spec.qualified, last_wm)
        return 0

    obj = bronze_object_name(SOURCE, spec.bronze_table)
    size = upload_dataframe_parquet(minio, df, obj)
    log.info(
        "%-26s  %6d linhas -> s3://bronze/%s  (%d KB)",
        spec.qualified,
        rows,
        obj,
        size // 1024,
    )

    if spec.watermark_column and spec.watermark_column in df.columns:
        new_wm = pd.to_datetime(df[spec.watermark_column]).max()
        write_watermark(wm_key, new_wm.isoformat())
        log.info("%-26s  watermark -> %s", spec.qualified, new_wm.isoformat())

    return rows


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--table",
        metavar="Schema.Tabela",
        help="extrai só esta tabela (ex.: Person.EmailAddress); default: todas do escopo",
    )
    args = parser.parse_args(argv)

    specs = TABLES
    if args.table:
        specs = [s for s in TABLES if s.qualified.lower() == args.table.lower()]
        if not specs:
            parser.error(
                f"tabela {args.table!r} fora do escopo. disponíveis: "
                + ", ".join(s.qualified for s in TABLES)
            )

    cfg = MSSQLConfig()
    log.info("conectando em SQL Server %s:%s/%s", cfg.host, cfg.port, cfg.database)
    engine = create_engine(cfg.url)
    minio = get_client()

    summary: dict[str, int] = {}
    for spec in specs:
        summary[spec.qualified] = extract_table(engine, minio, spec)

    total = sum(summary.values())
    log.info("=== resumo sqlserver -> bronze ===")
    for table, n in summary.items():
        log.info("  %-26s %8d", table, n)
    log.info("  %-26s %8d", "TOTAL", total)


if __name__ == "__main__":
    main()
