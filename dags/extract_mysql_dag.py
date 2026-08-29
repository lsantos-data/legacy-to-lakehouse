"""DAG de extração MySQL (Olist Brazilian E-commerce) -> Bronze.

`schedule=None` de propósito: só é disparada pela `bronze_pipeline_master`.
Reaproveita `ingestion.extract_mysql_to_bronze` (snapshot full das 9 tabelas).
"""
from __future__ import annotations

import pendulum
from airflow.sdk import dag, task


@dag(
    dag_id="extract_mysql_to_bronze",
    schedule=None,
    start_date=pendulum.datetime(2026, 1, 1, tz="UTC"),
    catchup=False,
    max_active_runs=1,
    tags=["bronze", "extract", "mysql"],
    doc_md=__doc__,
)
def extract_mysql_to_bronze_dag():
    @task
    def extract() -> None:
        from ingestion.extract_mysql_to_bronze import main

        main()

    extract()


extract_mysql_to_bronze_dag()
