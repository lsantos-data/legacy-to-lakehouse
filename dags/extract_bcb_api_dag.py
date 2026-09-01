"""DAG de extração da API do Banco Central (SGS) -> Bronze.

`schedule=None` de propósito: só é disparada pela `bronze_pipeline_master`.
Reaproveita `ingestion.extract_bcb_api_to_bronze` (séries usd_brl e eur_brl,
consulta por intervalo de datas — os fixes da Fase 1 já estão no módulo).
"""
from __future__ import annotations

import pendulum
from airflow.sdk import dag, task


@dag(
    dag_id="extract_bcb_api_to_bronze",
    schedule=None,
    start_date=pendulum.datetime(2026, 1, 1, tz="UTC"),
    catchup=False,
    max_active_runs=1,
    tags=["bronze", "extract", "api_bcb"],
    doc_md=__doc__,
)
def extract_bcb_api_to_bronze_dag():
    @task
    def extract() -> None:
        from ingestion.extract_bcb_api_to_bronze import main

        # main([]) e nao main(): o modulo ganhou argparse na Fase 4 (backfill
        # --start/--end) e parse_args(None) cai pra sys.argv, que dentro do
        # task runner do Airflow tem os args do scheduler -> quebra. Mesmo
        # padrao do extract_sqlserver_dag.py.
        main([])

    extract()


extract_bcb_api_to_bronze_dag()
