"""Store de watermark de extração incremental, com backend plugável.

Backend escolhido pela env var ``WATERMARK_BACKEND``:

  - ``file`` (padrão): arquivo texto em ``<WATERMARK_DIR>/<key>.txt``
    (mesmo comportamento da Fase 1, usado nas execuções manuais no host).
  - ``airflow_variable``: Airflow Variable de nome ``watermark__<key>``
    (usado dentro dos containers do Airflow — sobrevive a ``down/up``).

A ``key`` recebida dos callers pode conter ``/`` e ``.``
(ex.: ``"sqlserver/sales_salesorderheader"``). Ela é normalizada
exatamente como o backend de arquivo sempre normalizou
(``/`` -> ``__``, ``.`` -> ``_``, lower), então os dois backends usam o
mesmo identificador e a migração de valores é 1-para-1
(``dags/.watermarks/sqlserver__sales_salesorderheader.txt`` <->
Variable ``watermark__sqlserver__sales_salesorderheader``).
"""
from __future__ import annotations

import os

from ingestion.common.config import WATERMARK_DIR

BACKEND = os.getenv("WATERMARK_BACKEND", "file").strip().lower()
VARIABLE_PREFIX = "watermark__"


def normalize_key(key: str) -> str:
    """Mesma normalização histórica do backend de arquivo."""
    return key.replace("/", "__").replace(".", "_").lower()


def variable_name(key: str) -> str:
    """Nome da Airflow Variable correspondente a ``key`` (já normalizada ou não)."""
    return f"{VARIABLE_PREFIX}{normalize_key(key)}"


# --------------------------------------------------------------------------- #
# backend: file
# --------------------------------------------------------------------------- #
def _file_read(nkey: str) -> str | None:
    f = WATERMARK_DIR / f"{nkey}.txt"
    if not f.exists():
        return None
    return f.read_text(encoding="utf-8").strip() or None


def _file_write(nkey: str, value: str) -> None:
    WATERMARK_DIR.mkdir(exist_ok=True)
    (WATERMARK_DIR / f"{nkey}.txt").write_text(str(value), encoding="utf-8")


# --------------------------------------------------------------------------- #
# backend: airflow_variable
# --------------------------------------------------------------------------- #
def _variable_read(nkey: str) -> str | None:
    from airflow.sdk import Variable  # import tardio: só resolve dentro do Airflow

    value = Variable.get(f"{VARIABLE_PREFIX}{nkey}", default=None)
    return value or None


def _variable_write(nkey: str, value: str) -> None:
    from airflow.sdk import Variable

    Variable.set(f"{VARIABLE_PREFIX}{nkey}", str(value))


# --------------------------------------------------------------------------- #
# API pública (mesma assinatura de antes, em ingestion.common.config)
# --------------------------------------------------------------------------- #
def read_watermark(key: str) -> str | None:
    nkey = normalize_key(key)
    if BACKEND == "airflow_variable":
        return _variable_read(nkey)
    return _file_read(nkey)


def write_watermark(key: str, value: str) -> None:
    nkey = normalize_key(key)
    if BACKEND == "airflow_variable":
        _variable_write(nkey, value)
    else:
        _file_write(nkey, value)
