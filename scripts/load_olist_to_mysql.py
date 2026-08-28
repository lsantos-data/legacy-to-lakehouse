"""
Carrega os CSVs do dataset Olist (Kaggle) para o MySQL.

Pre-requisitos:
    pip install pandas sqlalchemy pymysql python-dotenv

Antes de rodar:
    1. Baixe o dataset em https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce
    2. Extraia os CSVs em ./sources/olist_csv

Uso:
    python scripts/load_olist_to_mysql.py --csv-dir ./sources/olist_csv
"""
import argparse
import os
from pathlib import Path

import pandas as pd
from dotenv import load_dotenv
from sqlalchemy import create_engine

load_dotenv()

MYSQL_USER = os.getenv("MYSQL_USER")
MYSQL_PASSWORD = os.getenv("MYSQL_PASSWORD")
MYSQL_DATABASE = os.getenv("MYSQL_DATABASE", "olist")
MYSQL_HOST = os.getenv("MYSQL_HOST", "localhost")
MYSQL_PORT = os.getenv("MYSQL_PORT", "3306")

# nome do arquivo CSV (como vem do Kaggle) -> nome da tabela no MySQL
FILE_TABLE_MAP = {
    "olist_customers_dataset.csv": "customers",
    "olist_orders_dataset.csv": "orders",
    "olist_order_items_dataset.csv": "order_items",
    "olist_order_payments_dataset.csv": "order_payments",
    "olist_order_reviews_dataset.csv": "order_reviews",
    "olist_products_dataset.csv": "products",
    "olist_sellers_dataset.csv": "sellers",
    "olist_geolocation_dataset.csv": "geolocation",
    "product_category_name_translation.csv": "product_category_translation",
}


def get_engine():
    url = (
        f"mysql+pymysql://{MYSQL_USER}:{MYSQL_PASSWORD}"
        f"@{MYSQL_HOST}:{MYSQL_PORT}/{MYSQL_DATABASE}"
    )
    return create_engine(url)


def load_csv(engine, csv_path: Path, table_name: str, chunksize: int = 5000) -> None:
    print(f"Carregando {csv_path.name} -> tabela `{table_name}`")
    reader = pd.read_csv(csv_path, chunksize=chunksize, encoding="utf-8")
    first_chunk = True
    total_rows = 0
    for chunk in reader:
        chunk.to_sql(
            table_name,
            con=engine,
            if_exists="replace" if first_chunk else "append",
            index=False,
        )
        first_chunk = False
        total_rows += len(chunk)
    print(f"  {total_rows} linhas carregadas.")


def main(csv_dir: str) -> None:
    engine = get_engine()
    csv_dir_path = Path(csv_dir)

    for filename, table_name in FILE_TABLE_MAP.items():
        csv_path = csv_dir_path / filename
        if not csv_path.exists():
            print(f"[aviso] arquivo nao encontrado, pulando: {csv_path}")
            continue
        load_csv(engine, csv_path, table_name)

    print("Concluido.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--csv-dir",
        required=True,
        help="Pasta com os CSVs do Olist baixados do Kaggle",
    )
    args = parser.parse_args()
    main(args.csv_dir)
