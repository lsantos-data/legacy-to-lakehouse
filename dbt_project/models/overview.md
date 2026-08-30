{% docs __overview__ %}

# Portfolio de Engenharia de Dados — Lucas Santos

Pipeline local, custo zero, migrando um backoffice legado (SQL Server /
AdventureWorks) pra uma plataforma analitica moderna, integrado com dado
real de e-commerce (Olist) e cambio (Banco Central).

## Arquitetura (medallion)

- **Bronze** — extracao incremental (watermark) de SQL Server e MySQL,
  mais a API do BCB, orquestrada por 4 DAGs no Airflow. Parquet
  particionado por data no MinIO (S3-compatible).
- **Silver** — staging em dbt-duckdb, lendo o Parquet direto do MinIO
  via `httpfs` (sem etapa de carga). Renomeia pra snake_case, tipa
  explicitamente, deduplica — sem regra de negocio.
- **Gold** — dois conjuntos de marts separados (AdventureWorks e Olist,
  negocios fictícios diferentes, grãos e moedas diferentes) mais uma
  ponte de câmbio que converte a receita do Olist (BRL) pra USD e
  compara com o AdventureWorks mes a mes.

## Qualidade de dados — duas camadas com perguntas diferentes

- **dbt tests** (`models/**/_*.yml`, `tests/*.sql`) — "minha
  TRANSFORMAÇÃO está correta?" (chave única depois do join, FK bate com
  a dimensão, o cálculo de `line_total` fecha).
- **Great Expectations** (`quality/ge_bronze_checks.py`, fora do dbt) —
  "o DADO BRUTO que chegou hoje está dentro do que eu espero?" (faixa
  de lat/lng plausível pro Brasil, nulos dentro do limite) — roda antes
  de qualquer transformação, pra pegar problema na origem.

{% enddocs %}
