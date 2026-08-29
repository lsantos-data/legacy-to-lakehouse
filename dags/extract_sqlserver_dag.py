"""DAG de extração SQL Server (AdventureWorks2022) -> Bronze.

`schedule=None` de propósito: esta DAG só é disparada pela
`bronze_pipeline_master`. Rodar com schedule próprio duplicaria a extração.

Reaproveita o mesmo código da Fase 1 (`ingestion.extract_sqlserver_to_bronze`),
montado em /opt/airflow/dags/ingestion pelo docker-compose. A conexão usa as
variáveis de ambiente injetadas nos containers (host = `sqlserver`).
"""
from __future__ import annotations

import pendulum
from airflow.sdk import dag, task


@dag(
    dag_id="extract_sqlserver_to_bronze",
    schedule=None,
    start_date=pendulum.datetime(2026, 1, 1, tz="UTC"),
    catchup=False,
    max_active_runs=1,
    tags=["bronze", "extract", "sqlserver"],
    doc_md=__doc__,
)
def extract_sqlserver_to_bronze_dag():
    @task
    def extract() -> None:
        # import tardio: mantém o parse da DAG leve no dag-processor
        from ingestion.extract_sqlserver_to_bronze import main

        main([])  # lista vazia = todas as tabelas do escopo (sem --table)

    extract()


extract_sqlserver_to_bronze_dag()
