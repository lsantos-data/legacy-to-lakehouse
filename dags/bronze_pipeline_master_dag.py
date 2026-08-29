"""DAG mestre da camada Bronze.

Única DAG com schedule real (`@daily`). Dispara as 3 DAGs de extração em
paralelo e só fecha como sucesso quando as três terminam
(`TriggerDagRunOperator(wait_for_completion=True)`).

As 3 DAGs de extração ficam com `schedule=None` — orquestração fica
centralizada aqui, sem risco de extração duplicada.
"""
from __future__ import annotations

import pendulum
from airflow.sdk import dag
from airflow.providers.standard.operators.trigger_dagrun import TriggerDagRunOperator

EXTRACTION_DAGS = [
    ("trigger_sqlserver", "extract_sqlserver_to_bronze"),
    ("trigger_mysql", "extract_mysql_to_bronze"),
    ("trigger_bcb_api", "extract_bcb_api_to_bronze"),
]


@dag(
    dag_id="bronze_pipeline_master",
    schedule="@daily",
    start_date=pendulum.datetime(2026, 1, 1, tz="UTC"),
    catchup=False,
    max_active_runs=1,  # nunca 2 pipelines concorrentes (evita extração duplicada + OOM)
    tags=["bronze", "orchestration", "master"],
    doc_md=__doc__,
)
def bronze_pipeline_master():
    # sem dependências entre eles -> as 3 extrações rodam em paralelo
    for task_id, dag_id in EXTRACTION_DAGS:
        TriggerDagRunOperator(
            task_id=task_id,
            trigger_dag_id=dag_id,
            wait_for_completion=True,
            poke_interval=15,
            reset_dag_run=True,          # permite re-disparo no mesmo dia (re-run manual)
            allowed_states=["success"],
            failed_states=["failed"],
        )


bronze_pipeline_master()
