"""Configuração compartilhada dos extratores da camada Bronze.

Lê o `.env` da raiz do projeto e expõe:
  - configs de conexão (SQL Server, MySQL, MinIO);
  - o padrão de nomeação de objeto no Bronze
    ({source}/{table}/dt=YYYY-MM-DD/{table}_{ts}.parquet);
  - helpers de watermark de extração incremental, gravados em arquivos
    locais dentro de `.watermarks/` (isso é temporário — migra pra dentro
    do Airflow na Fase 2).
"""
from __future__ import annotations

import os
from dataclasses import dataclass, field
from datetime import date, datetime
from pathlib import Path

from dotenv import load_dotenv
from sqlalchemy import URL

PROJECT_ROOT = Path(__file__).resolve().parents[2]
load_dotenv(PROJECT_ROOT / ".env")

BRONZE_BUCKET = os.getenv("BRONZE_BUCKET", "bronze")
WATERMARK_DIR = PROJECT_ROOT / ".watermarks"


def _require(name: str) -> str:
    value = os.getenv(name)
    if not value:
        raise RuntimeError(
            f"variável de ambiente obrigatória ausente no .env: {name}"
        )
    return value


@dataclass(frozen=True)
class MSSQLConfig:
    host: str = os.getenv("MSSQL_HOST", "localhost")
    port: int = int(os.getenv("MSSQL_PORT", "1433"))
    database: str = os.getenv("MSSQL_DATABASE", "AdventureWorks2022")
    user: str = os.getenv("MSSQL_USER", "sa")
    password: str = field(default_factory=lambda: _require("MSSQL_SA_PASSWORD"))

    @property
    def url(self) -> URL:
        return URL.create(
            "mssql+pymssql",
            username=self.user,
            password=self.password,
            host=self.host,
            port=self.port,
            database=self.database,
        )


@dataclass(frozen=True)
class MySQLConfig:
    host: str = os.getenv("MYSQL_HOST", "localhost")
    port: int = int(os.getenv("MYSQL_PORT", "3306"))
    database: str = os.getenv("MYSQL_DATABASE", "olist")
    user: str = field(default_factory=lambda: _require("MYSQL_USER"))
    password: str = field(default_factory=lambda: _require("MYSQL_PASSWORD"))

    @property
    def url(self) -> URL:
        return URL.create(
            "mysql+pymysql",
            username=self.user,
            password=self.password,
            host=self.host,
            port=self.port,
            database=self.database,
        )


@dataclass(frozen=True)
class MinIOConfig:
    endpoint: str = os.getenv("MINIO_ENDPOINT", "localhost:9000")
    access_key: str = field(default_factory=lambda: _require("MINIO_ROOT_USER"))
    secret_key: str = field(default_factory=lambda: _require("MINIO_ROOT_PASSWORD"))
    secure: bool = os.getenv("MINIO_SECURE", "false").strip().lower() == "true"


# --------------------------------------------------------------------------- #
# Nomeação de objeto no Bronze
# --------------------------------------------------------------------------- #
def today_partition() -> str:
    """Partição do dia no formato dt=YYYY-MM-DD (só o valor YYYY-MM-DD)."""
    return date.today().isoformat()


def bronze_object_name(
    source: str, table: str, dt: str | None = None, *, suffix: str = "parquet"
) -> str:
    """Caminho do objeto (relativo ao bucket) para uma extração.

    Ex.: sqlserver/sales_salesorderheader/dt=2026-08-28/sales_salesorderheader_20260828T142530.parquet
    """
    dt = dt or today_partition()
    ts = datetime.now().strftime("%Y%m%dT%H%M%S")
    return f"{source}/{table}/dt={dt}/{table}_{ts}.{suffix}"


# --------------------------------------------------------------------------- #
# Watermark de extração incremental (arquivos locais — temporário até a Fase 2)
# --------------------------------------------------------------------------- #
def _watermark_file(key: str) -> Path:
    safe = key.replace("/", "__").replace(".", "_").lower()
    return WATERMARK_DIR / f"{safe}.txt"


def read_watermark(key: str) -> str | None:
    f = _watermark_file(key)
    if not f.exists():
        return None
    return f.read_text(encoding="utf-8").strip() or None


def write_watermark(key: str, value: str) -> None:
    WATERMARK_DIR.mkdir(exist_ok=True)
    _watermark_file(key).write_text(str(value), encoding="utf-8")
