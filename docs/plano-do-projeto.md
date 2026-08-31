# Pipeline de Engenharia de Dados Ponta a Ponta — Arquitetura Medallion (100% local, custo zero)

> ⚠️ **Este é o plano ORIGINAL, pré-execução.** Várias decisões mudaram
> durante a implementação real (ex: governança virou Dynamic Data
> Masking no SQL Server, não roles no Postgres; nunca houve PR/hooks
> formais; a versão de Python evoluiu). Para o estado real e as
> decisões efetivamente tomadas, ver [`docs/progresso.md`](progresso.md).

Projeto guiado para portfólio de Engenheiro(a) de Dados Pleno/Sênior, desenhado para cobrir, com evidência prática, os requisitos das vagas que você está mirando.

---

## 1. Mapeamento vaga → o que você vai construir

| Requisito da vaga | O que o projeto entrega | Ferramenta gratuita usada |
|---|---|---|
| Python avançado para dados | Scripts de extração, transformação e testes | Python 3.11 |
| Pandas | Tratamento de dados na camada Bronze→Silver | Pandas |
| PySpark | Job de processamento em lote de maior volume | PySpark (modo local) |
| Apache Airflow / DAGs | Orquestração de todo o pipeline | Airflow via Docker |
| dbt-core + migração SQL→dbt | Modelos Silver/Gold, migração de uma view SQL legada | dbt-core |
| Git e versionamento | Repositório com branches, PRs, hooks | Git + GitHub (grátis) |
| SQL Server avançado + tuning | Banco de origem com exercícios de performance | SQL Server Developer Edition (Docker, grátis) |
| Arquitetura Medallion | Bronze / Silver / Gold implementados de ponta a ponta | MinIO (S3-compatible) + dbt |
| Data quality | Testes automatizados e métricas de qualidade | dbt tests + Great Expectations |
| Governança, proteção de dados, compliance | Mascaramento de PII, catálogo, controle de acesso | dbt + views + Postgres roles |
| Cloud (AWS) | Camadas nomeadas e desenhadas como AWS (S3/Glue/Redshift), mas rodando local | MinIO simula S3 |
| BigQuery / Dataflow / Snowflake | Não implementados ao vivo (custo), mas documentados como adaptação | Nota de portabilidade (seção 8) |
| Integração de múltiplos serviços/APIs | Fonte adicional via API pública orquestrada pelo Airflow | requests + Airflow |
| Bancos relacionais diversos (Oracle, MySQL) | MySQL como segunda fonte OLTP | MySQL (Docker) |

> Nota honesta pra entrevista: você não vai "ter usado AWS/Snowflake/BigQuery" de verdade — e tudo bem dizer isso. O que você vai poder afirmar com segurança é: "implementei um pipeline Medallion completo com Airflow e dbt, e sei exatamente o que trocaria pra rodar em AWS ou GCP" (seção 8 documenta isso). Isso é mais forte do que decorar nomes de serviço.

---

## 1.1 Fontes de dados definidas

**SQL Server → AdventureWorks (OLTP)**
Banco de demonstração oficial da Microsoft, com schemas `Sales`, `Production`, `Person`, `HumanResources` — views e stored procedures em T-SQL legado prontas pra migrar pra dbt.
- Página oficial com os links de download por versão do SQL Server e instruções de restore: https://learn.microsoft.com/en-us/sql/samples/adventureworks-install-configure
- Repositório com os arquivos `.bak` e scripts de instalação: https://github.com/microsoft/sql-server-samples/tree/master/samples/databases/adventure-works
- Baixe o `.bak` correspondente à versão do SQL Server que for usar na imagem Docker (ex: `AdventureWorks2019.bak` para uma imagem `mssql-server:2019`), copie pro volume do container e rode um `RESTORE DATABASE`.

**MySQL → Olist Brazilian E-commerce (Kaggle)**
~100 mil pedidos reais de um marketplace brasileiro, dividido em várias tabelas (clientes, pedidos, itens, pagamentos, avaliações, geolocalização, vendedores).
- Dataset: https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce
- Baixe via `kaggle datasets download -d olistbr/brazilian-ecommerce` (precisa de uma conta Kaggle gratuita + API token) ou pelo botão de download direto no site.
- Os arquivos vêm em CSV — carregue no MySQL com um script Python (`pandas.to_sql` ou `LOAD DATA INFILE`).

**API pública (terceira fonte, opcional/diferencial)**
Sugestão: API do Banco Central do Brasil (câmbio/indicadores) — gratuita, sem autenticação, `https://api.bcb.gov.br`. Encaixa bem no domínio financeiro/e-commerce (ex: converter valores de pedidos pra USD como métrica de negócio na camada Gold).

---

## 2. Arquitetura

Fontes (SQL Server + MySQL + API pública) → **Airflow** orquestra a extração → **Bronze** (dados brutos em Parquet, no MinIO, simulando S3) → **dbt** transforma em **Silver** (limpo, testado, conformado) → **dbt** agrega em **Gold** (marts de negócio) → consumo via SQL/BI (DuckDB ou Postgres como warehouse analítico).

Perpassando todas as camadas: testes de qualidade (dbt tests + Great Expectations), governança (mascaramento de PII, catálogo via dbt docs) e versionamento (Git).

---

## 3. Estrutura de pastas sugerida

```
data-eng-portfolio/
├── docker-compose.yml
├── README.md
├── .env.example
├── sources/
│   ├── sqlserver_init/        # scripts de criação e carga inicial (OLTP fake)
│   └── mysql_init/
├── airflow/
│   ├── dags/
│   │   ├── extract_sqlserver_to_bronze.py
│   │   ├── extract_mysql_to_bronze.py
│   │   ├── extract_api_to_bronze.py
│   │   └── run_dbt_pipeline.py
│   └── plugins/
├── ingestion/
│   ├── extract_pandas.py
│   └── extract_pyspark_heavy_table.py
├── dbt_project/
│   ├── models/
│   │   ├── staging/           # silver (1 modelo por fonte)
│   │   ├── intermediate/
│   │   └── marts/             # gold
│   ├── tests/                 # testes customizados
│   ├── macros/
│   └── dbt_project.yml
├── data_quality/
│   └── ge_suites/              # Great Expectations
├── governance/
│   ├── pii_masking_views.sql
│   └── roles_and_grants.sql
└── docs/
    ├── arquitetura.png
    └── decisoes_tecnicas.md
```

---

## 4. Ambiente (docker-compose)

Serviços que sobem localmente, todos gratuitos e open source:

- `sqlserver` → Microsoft SQL Server 2022 Developer Edition (imagem oficial, grátis para estudo/dev)
- `mysql` → MySQL 8
- `minio` → armazenamento de objetos compatível com S3 (simula seu data lake AWS)
- `airflow-webserver` / `airflow-scheduler` / `postgres` (metadata do Airflow)
- `dbt` → roda como container ou via venv local
- `duckdb` → não precisa de container, é embutido (arquivo local) — funciona muito bem como "warehouse analítico" gratuito, colunar como Snowflake/BigQuery

Comandos-chave:
```bash
docker compose up -d sqlserver mysql minio postgres
docker compose up -d airflow-webserver airflow-scheduler
docker compose exec airflow-webserver airflow users create --role Admin ...
```

---

## 5. Roteiro por fases

### Fase 0 — Setup (2-3 dias)
- Subir todos os containers, validar conexões.
- Criar repositório Git com `.gitignore`, `pre-commit` configurado (black, sqlfluff, isort).
- Baixar o `.bak` do AdventureWorks e restaurar no container do SQL Server (seção 1.1).
- Baixar o Olist no Kaggle e carregar os CSVs no MySQL via script Python.

**Entregável:** ambiente reproduzível com `docker compose up` + os dois bancos de origem já populados com dados reais (não fake).

### Fase 1 — Extração e camada Bronze (1 semana)
- Scripts Python + Pandas conectando via `pyodbc`/`sqlalchemy` no SQL Server e `mysql-connector` no MySQL.
- Extração incremental (não full-load toda vez): usar coluna de `updated_at` ou CDC simples.
- Gravar como Parquet particionado por data no MinIO (`bronze/sqlserver/pedidos/dt=2026-08-28/...`).
- Adicionar terceira fonte: uma API pública gratuita (ex: cotação de moeda, dados climáticos, IBGE) — isso cobre o diferencial "integração de múltiplos serviços e APIs".

**Entregável:** dados brutos, imutáveis, versionados por data, de 3 fontes distintas.

### Fase 2 — Orquestração com Airflow (1 semana)
- Uma DAG por fonte + uma DAG "mestre" que dispara o pipeline dbt depois que as extrações terminam (usando `TriggerDagRunOperator` ou sensors).
- Usar `TaskGroup`, retries, alertas de falha (e-mail/log), SLA.
- Documentar decisões de particionamento e agendamento (ex: `schedule_interval` diário).

**Entregável:** DAGs versionadas, com dependências claras entre extração e transformação, visíveis na UI do Airflow.

### Fase 3 — Silver: dbt-core + migração de SQL legado (1-2 semanas)
- Pegue uma query SQL "raiz" (algo tipo um relatório antigo escrito em SQL puro, com CTEs longas) e **migre para modelos dbt modulares** — isso é literalmente um dos requisitos da vaga ("vivência na migração de códigos SQL para DBT").
- Modelos de staging: um por tabela de origem, com renomeação de colunas, tipagem, deduplicação.
- Usar `dbt-duckdb` como adapter (grátis, sem servidor, e comporta-se de forma parecida com Snowflake/BigQuery em termos de sintaxe analítica).
- Configurar `sources.yml` apontando pro Bronze.

**Entregável:** modelos Silver documentados, testados, com lineage visível em `dbt docs generate`.

### Fase 4 — Gold: modelagem de negócio (1 semana)
- Marts dimensionais (ex: `fct_pedidos`, `dim_clientes`) seguindo star schema.
- Métricas de negócio calculadas (ex: ticket médio, churn, LTV — dependendo do domínio escolhido).
- Macros customizadas em dbt (ex: cálculo de datas fiscais, formatação padrão).

**Entregável:** camada Gold pronta para consumo por BI, com documentação de negócio.

### Fase 5 — PySpark para volume (3-4 dias)
- Escolher a tabela de maior volume (ou gerar uma sintética com milhões de linhas) e reescrever parte do processamento Bronze→Silver em PySpark local, comparando performance com a versão Pandas.
- Isso demonstra que você sabe quando usar Pandas vs Spark — pergunta clássica de entrevista sênior.

**Entregável:** notebook ou script comparando as duas abordagens com métricas de tempo/memória.

### Fase 6 — Data quality (1 semana)
- Testes dbt: `not_null`, `unique`, `relationships`, `accepted_values` + testes customizados de negócio (ex: "valor do pedido nunca negativo").
- Great Expectations rodando como uma etapa da DAG do Airflow, validando o Bronze antes de liberar pro dbt (fail-fast).
- Dashboard simples (ou relatório) de qualidade: % de linhas rejeitadas, testes que falharam por execução.

**Entregável:** pipeline que **para** e alerta quando a qualidade cai abaixo de um limiar.

### Fase 7 — Governança e compliance (3-4 dias)
- Mascaramento de PII: views que ofuscam CPF/e-mail/telefone na camada Silver, deixando dado sensível acessível só numa camada restrita.
- Controle de acesso simulado: roles no Postgres/DuckDB (`analyst_role` só vê Gold mascarado, `engineer_role` vê tudo).
- Catálogo de dados: usar o `dbt docs` como catálogo, com descrições de cada coluna, tags de sensibilidade (`pii: true` no `schema.yml`).
- Documento curto (`docs/governanca.md`) explicando como isso se relaciona com LGPD.

**Entregável:** evidência de que você pensa em governança além de "só fazer o pipeline rodar" — é isso que diferencia pleno de sênior.

### Fase 8 — Performance tuning em SQL Server (3-4 dias)
- Na fonte, criar índices, analisar planos de execução (`SET STATISTICS IO`, `EXPLAIN`/execution plan), otimizar uma query lenta de propósito e documentar o antes/depois.
- Isso é um requisito explícito da vaga que a imagem mostra ("SQL Server, incluindo performance tuning").

**Entregável:** relatório de tuning com query original, plano de execução, mudança aplicada, ganho medido.

### Fase 9 — Git, CI e portfólio final (3-4 dias)
- GitHub Actions gratuito rodando `dbt test` + lint a cada push (CI simples).
- README caprichado: arquitetura, decisões técnicas, como rodar, prints da UI do Airflow e do `dbt docs`.
- Gravar um vídeo curto (Loom, grátis) de 3-5 min explicando o projeto — muita gente recrutadora assiste isso antes da entrevista técnica.

**Entregável:** repositório público, pronto para linkar no LinkedIn/currículo.

---

## 6. Cronograma sugerido (parte-time, ~10-12h/semana)

| Semana | Foco |
|---|---|
| 1 | Fase 0 + Fase 1 |
| 2 | Fase 1 (fim) + Fase 2 |
| 3-4 | Fase 3 |
| 5 | Fase 4 |
| 6 | Fase 5 + Fase 6 |
| 7 | Fase 7 + Fase 8 |
| 8 | Fase 9 + revisão geral |

~8 semanas para o projeto completo. Se precisar de algo mais rápido pra uma entrevista específica, as fases 1-4 (extração → Bronze → Silver → Gold com Airflow e dbt) já cobrem os requisitos "obrigatórios" da vaga da imagem; 5-9 são o que te diferencia como sênior.

---

## 7. Snippets de partida

**Exemplo de DAG (Airflow):**
```python
from airflow import DAG
from airflow.operators.python import PythonOperator
from datetime import datetime

with DAG(
    "extract_sqlserver_to_bronze",
    schedule_interval="@daily",
    start_date=datetime(2026, 1, 1),
    catchup=False,
    tags=["bronze", "sqlserver"],
) as dag:

    extract_pedidos = PythonOperator(
        task_id="extract_pedidos",
        python_callable=extract_table_to_parquet,
        op_kwargs={"table": "pedidos", "incremental_column": "updated_at"},
    )
```

**Exemplo de modelo dbt (silver):**
```sql
-- models/staging/stg_pedidos.sql
with source as (
    select * from {{ source('bronze', 'pedidos') }}
),
renamed as (
    select
        id_pedido            as order_id,
        id_cliente           as customer_id,
        cast(valor as decimal(10,2)) as order_value,
        data_pedido          as order_date
    from source
    where valor >= 0  -- regra de negócio simples
)
select * from renamed
```

**Exemplo de teste customizado dbt:**
```sql
-- tests/assert_order_value_not_negative.sql
select *
from {{ ref('stg_pedidos') }}
where order_value < 0
```

---

## 8. Como portar para nuvem real depois (sem reescrever tudo)

O projeto foi desenhado para que a troca de infraestrutura seja só configuração, não reescrita de lógica:

- **MinIO → S3**: troca só o endpoint/credenciais no client S3 (o código já usa a API S3).
- **DuckDB/Postgres → Snowflake ou BigQuery**: dbt já abstrai isso — troca o `profiles.yml` pelo adapter certo (`dbt-snowflake` ou `dbt-bigquery`); os modelos SQL continuam quase idênticos.
- **Airflow local → MWAA (AWS) ou Cloud Composer (GCP)**: as DAGs em si não mudam, só a infraestrutura que as executa.
- **PySpark local → EMR/Glue (AWS) ou Dataflow/Dataproc (GCP)**: o código PySpark roda igual; muda o cluster manager.

Vale colocar essa seção no README do projeto — mostra maturidade de arquitetura sem precisar ter gastado dinheiro.

---

## 9. Recursos gratuitos de estudo

- Documentação oficial do dbt (dbt Labs) — free tier e docs cobrem tudo que você precisa.
- Airflow: guia oficial "Getting started" + repositório `apache/airflow` tem exemplos de DAGs.
- Great Expectations: docs oficiais têm tutorial completo com dados de exemplo.
- SQL Server Developer Edition: gratuita para uso não-produtivo (Microsoft permite estudo/dev).
- "The Data Engineering Cookbook" (repositório gratuito no GitHub) — bom complemento teórico.
