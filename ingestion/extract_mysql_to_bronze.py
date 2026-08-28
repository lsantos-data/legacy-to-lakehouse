"""Extração do MySQL (Olist Brazilian E-commerce) para o Bronze.

O Olist é um dump estático do Kaggle e não tem coluna confiável de
`updated_at`, então aqui a extração é um *snapshot full* por execução,
particionado por data (`dt=YYYY-MM-DD`). Cada dia guarda a foto completa
das tabelas — a deduplicação/conformação fica pra Silver (dbt).

Executar a partir da raiz do projeto:
    python -m ingestion.extract_mysql_to_bronze
"""
from __future__ import annotations

import logging

import pandas as pd
from sqlalchemy import create_engine, text

from ingestion.common.config import MySQLConfig, bronze_object_name
from ingestion.common.minio_client import get_client, upload_dataframe_parquet

logging.basicConfig(
    level=logging.INFO, format="%(asctime)s %(levelname)-7s %(message)s"
)
log = logging.getLogger("extract_mysql")

SOURCE = "mysql"

TABLES: list[str] = [
    "customers",
    "orders",
    "order_items",
    "order_payments",
    "order_reviews",
    "products",
    "sellers",
    "geolocation",
    "product_category_translation",
]


def extract_table(engine, minio, table: str) -> int:
    df = pd.read_sql(text(f"SELECT * FROM {table}"), engine)
    rows = len(df)

    obj = bronze_object_name(SOURCE, table)
    size = upload_dataframe_parquet(minio, df, obj)
    log.info(
        "%-30s  %7d linhas -> s3://bronze/%s  (%d KB)",
        table,
        rows,
        obj,
        size // 1024,
    )
    return rows


def main() -> None:
    cfg = MySQLConfig()
    log.info("conectando em MySQL %s:%s/%s", cfg.host, cfg.port, cfg.database)
    engine = create_engine(cfg.url)
    minio = get_client()

    summary: dict[str, int] = {}
    for table in TABLES:
        summary[table] = extract_table(engine, minio, table)

    total = sum(summary.values())
    log.info("=== resumo mysql -> bronze ===")
    for table, n in summary.items():
        log.info("  %-30s %9d", table, n)
    log.info("  %-30s %9d", "TOTAL", total)


if __name__ == "__main__":
    main()
