"""
Fase 6 — checagem de qualidade de dados na camada Bronze, com Great
Expectations, ANTES da promocao pra Silver (dbt). A ideia e separar dois
tipos de teste que respondem perguntas diferentes:

  - dbt tests (models/**/_*.yml, tests/*.sql) -> "minha TRANSFORMACAO
    esta correta?" (chave unica depois do join, FK bate com a
    dimensao, o calculo fecha).
  - Great Expectations (aqui)                 -> "o DADO BRUTO que
    chegou hoje esta dentro do que eu espero?" (faixa de valor
    plausivel, nulos dentro do limite) — roda ANTES de qualquer
    transformacao, pra pegar problema de origem antes dele se propagar
    pro resto do pipeline.

Nao esta plugado no Airflow ainda de proposito — fica como proximo
passo natural (um PythonOperator rodando este script logo depois da
extracao, antes do trigger do dbt). Aqui o objetivo da fase e ter as
expectativas certas definidas e validadas manualmente primeiro.

ATENCAO (agente): a API "Fluent" do Great Expectations mudou bastante
entre as versoes 0.18 / 1.0 / 1.x. Se algum metodo abaixo (add_pandas,
add_dataframe_asset, add_batch_definition_whole_dataframe, etc.) nao
bater com o que esta instalado, confira `pip show great_expectations` e
ajuste pro padrao real da versao — mesmo espirito das correcoes de
boto3/minio e Java que ja fizemos: a INTENCAO (quais expectativas,
sobre quais colunas) importa mais que a sintaxe exata da chamada.

Uso:
    python -m quality.ge_bronze_checks
"""
import sys
from pathlib import Path

import great_expectations as gx
import pandas as pd

from ingestion.common.minio_client import get_client

BUCKET = "bronze"
DATA_DIR = Path("quality/data")

TABLE_PREFIXES = {
    "geolocation": "mysql/geolocation/",
    "sales_salesorderheader": "sqlserver/sales_salesorderheader/",
}


def _download_table(prefix: str, local_dir: Path) -> list:
    local_dir.mkdir(parents=True, exist_ok=True)
    client = get_client()
    downloaded = []
    for obj in client.list_objects(BUCKET, prefix=prefix, recursive=True):
        if not obj.object_name.endswith(".parquet"):
            continue
        local_path = local_dir / obj.object_name.replace("/", "__")
        client.fget_object(BUCKET, obj.object_name, str(local_path))
        downloaded.append(local_path)
    return downloaded


def _load_table(name: str, prefix: str) -> pd.DataFrame:
    local_dir = DATA_DIR / name
    files = sorted(local_dir.glob("*.parquet")) if local_dir.exists() else []
    if not files:
        print(f"[{name}] baixando do Bronze (s3://{BUCKET}/{prefix}) ...")
        files = _download_table(prefix, local_dir)
    if not files:
        raise SystemExit(f"[{name}] nenhum parquet encontrado em s3://{BUCKET}/{prefix}")
    return pd.concat((pd.read_parquet(f) for f in files), ignore_index=True)


def _validate(context, df: pd.DataFrame, asset_name: str, expectations: list) -> list:
    data_source = context.data_sources.add_pandas(f"bronze_{asset_name}")
    data_asset = data_source.add_dataframe_asset(name=asset_name)
    batch_definition = data_asset.add_batch_definition_whole_dataframe("batch")
    batch = batch_definition.get_batch(batch_parameters={"dataframe": df})

    results = []
    for expectation in expectations:
        result = batch.validate(expectation)
        results.append((expectation, result.success))
    return results


def _print_results(title: str, results: list) -> bool:
    print(f"\n{title}")
    all_passed = True
    for expectation, success in results:
        status = "OK" if success else "FALHOU"
        column = getattr(expectation, "column", "-")
        print(f"  [{status}] {type(expectation).__name__} ({column})")
        all_passed = all_passed and success
    return all_passed


def main():
    context = gx.get_context(mode="ephemeral")
    all_passed = True

    # --- geolocation (Olist / MySQL) ------------------------------
    geo = _load_table("geolocation", TABLE_PREFIXES["geolocation"])
    geo_expectations = [
        gx.expectations.ExpectColumnValuesToNotBeNull(column="geolocation_zip_code_prefix"),
        # Bounding box aproximado do Brasil continental.
        gx.expectations.ExpectColumnValuesToBeBetween(
            column="geolocation_lat", min_value=-35, max_value=6
        ),
        gx.expectations.ExpectColumnValuesToBeBetween(
            column="geolocation_lng", min_value=-75, max_value=-30
        ),
    ]
    results = _validate(context, geo, "geolocation", geo_expectations)
    all_passed = _print_results("geolocation (Bronze / MySQL / Olist)", results) and all_passed

    # --- sales_salesorderheader (AdventureWorks / SQL Server) ------
    # Bronze preserva os nomes originais (CamelCase) — so o dbt renomeia
    # pra snake_case na Silver.
    header = _load_table(
        "sales_salesorderheader", TABLE_PREFIXES["sales_salesorderheader"]
    )
    header_expectations = [
        gx.expectations.ExpectColumnValuesToNotBeNull(column="CustomerID"),
        gx.expectations.ExpectColumnValuesToNotBeNull(column="OrderDate"),
        gx.expectations.ExpectColumnValuesToBeBetween(column="TotalDue", min_value=0),
    ]
    results = _validate(context, header, "sales_salesorderheader", header_expectations)
    all_passed = (
        _print_results("sales_salesorderheader (Bronze / SQL Server / AdventureWorks)", results)
        and all_passed
    )

    print()
    if not all_passed:
        print("Uma ou mais expectativas falharam.")
        sys.exit(1)
    print("Todas as expectativas passaram.")


if __name__ == "__main__":
    main()
