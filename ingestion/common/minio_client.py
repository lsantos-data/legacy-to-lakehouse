"""Cliente MinIO e helper de upload de DataFrame como Parquet para o Bronze."""
from __future__ import annotations

import io
import logging

import pandas as pd
from minio import Minio

from ingestion.common.config import BRONZE_BUCKET, MinIOConfig

log = logging.getLogger(__name__)


def get_client(cfg: MinIOConfig | None = None) -> Minio:
    cfg = cfg or MinIOConfig()
    return Minio(
        cfg.endpoint,
        access_key=cfg.access_key,
        secret_key=cfg.secret_key,
        secure=cfg.secure,
    )


def ensure_bucket(client: Minio, bucket: str = BRONZE_BUCKET) -> None:
    if not client.bucket_exists(bucket):
        client.make_bucket(bucket)
        log.info("bucket criado: %s", bucket)


def upload_dataframe_parquet(
    client: Minio,
    df: pd.DataFrame,
    object_name: str,
    bucket: str = BRONZE_BUCKET,
) -> int:
    """Serializa `df` como Parquet (pyarrow) e envia pro MinIO. Retorna bytes gravados."""
    ensure_bucket(client, bucket)

    buffer = io.BytesIO()
    df.to_parquet(buffer, engine="pyarrow", index=False)
    size = buffer.tell()
    buffer.seek(0)

    client.put_object(
        bucket,
        object_name,
        buffer,
        length=size,
        content_type="application/octet-stream",
    )
    return size
