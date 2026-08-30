"""
Baixa todos os parquet de bronze/mysql/geolocation/ do MinIO pra um
diretorio local, uma unica vez. Isola a variavel que o benchmark quer
medir (processamento) da variavel de I/O — Pandas e PySpark leem os
MESMOS arquivos locais depois disso.

Uso (raiz do projeto):
    python -m benchmark.download_geolocation_bronze

AJUSTADO (agente): o projeto usa a lib `minio` (nao boto3), entao aqui e
`get_client()` + list_objects/fget_object, nao `get_s3_client()`.
"""
from pathlib import Path

from ingestion.common.minio_client import get_client

BUCKET = "bronze"
PREFIX = "mysql/geolocation/"
LOCAL_DIR = Path("benchmark/data/geolocation")


def main():
    LOCAL_DIR.mkdir(parents=True, exist_ok=True)
    client = get_client()

    total = 0
    for obj in client.list_objects(BUCKET, prefix=PREFIX, recursive=True):
        key = obj.object_name
        if not key.endswith(".parquet"):
            continue
        local_path = LOCAL_DIR / key.replace("/", "__")
        client.fget_object(BUCKET, key, str(local_path))
        print(f"baixado: {key} -> {local_path}")
        total += 1

    print(f"\n{total} arquivo(s) baixado(s) para {LOCAL_DIR}/")


if __name__ == "__main__":
    main()
