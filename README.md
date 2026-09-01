# legacy-to-lakehouse

**De um backoffice legado em SQL Server a uma plataforma analítica moderna —
100% local, custo zero.**

[![CI](https://github.com/lsantos-data/legacy-to-lakehouse/actions/workflows/ci.yml/badge.svg)](https://github.com/lsantos-data/legacy-to-lakehouse/actions/workflows/ci.yml)
&nbsp;![licença: MIT](https://img.shields.io/badge/licen%C3%A7a-MIT-blue)
&nbsp;![ambiente: Docker Compose](https://img.shields.io/badge/ambiente-Docker%20Compose-2496ED)
&nbsp;![custo: zero](https://img.shields.io/badge/custo-zero-brightgreen)

Pipeline de dados que simula uma migração real: um backoffice corporativo em
SQL Server (AdventureWorks) sendo modernizado e integrado com dado de
e-commerce (Olist, Brasil) e câmbio (Banco Central) — usando o mesmo stack
que aparece nas vagas de Engenheiro de Dados Pleno/Sênior no Brasil hoje:
**Airflow, dbt, PySpark, SQL Server avançado, governança de dados.**

Todo o ambiente sobe com `docker compose up` — sem conta em nuvem, sem
cartão de crédito, sem serviço pago.

## Arquitetura

```mermaid
flowchart LR
    subgraph Fontes
        SQL[("SQL Server<br/>AdventureWorks")]
        MY[("MySQL<br/>Olist e-commerce")]
        BCB["API BCB<br/>câmbio USD/EUR"]
    end

    subgraph Orquestracao["Orquestração"]
        AF["Airflow<br/>4 DAGs, watermark incremental"]
    end

    subgraph Bronze["Bronze — MinIO / Parquet"]
        BZ["Dado bruto,<br/>particionado por data"]
    end

    subgraph Silver["Silver — dbt + DuckDB"]
        SV["18 staging models<br/>snake_case, tipado, deduplicado"]
    end

    subgraph Gold["Gold — marts de negócio"]
        G1["AdventureWorks<br/>dim/fact"]
        G2["Olist<br/>dim/fact"]
        G3["Câmbio<br/>ponte USD ↔ BRL"]
    end

    SQL --> AF
    MY --> AF
    BCB --> AF
    AF --> BZ
    BZ -->|"httpfs, sem etapa de carga"| SV
    SV --> G1
    SV --> G2
    SV --> G3
```

**Por que dois conjuntos de marts, não um fato único?** AdventureWorks e
Olist são negócios fictícios diferentes — grãos e moedas diferentes.
Forçar um fato comum seria modelagem artificial só pra parecer mais
"integrado". A integração real está na ponte de câmbio, que compara
receita em USD mês a mês entre os dois.

## Stack

| Camada | Tecnologia | Por quê |
|---|---|---|
| Orquestração | Apache Airflow 3.3.1 | Padrão de mercado, watermark-based incremental load |
| Storage | MinIO (S3-compatible) | Simula um data lake sem custo de nuvem |
| Transformação | dbt-core + dbt-duckdb | Lê Parquet direto via `httpfs`, sem etapa de carga |
| Warehouse (simulado) | DuckDB | Colunar, zero custo, comportamento parecido com Snowflake/BigQuery |
| Qualidade de dado | dbt tests + Great Expectations | Duas perguntas diferentes: "minha transformação está certa?" vs "o dado bruto está dentro do esperado?" |
| Governança | Dynamic Data Masking (SQL Server) | Masking real no motor, não simulado |
| Benchmark | Pandas vs PySpark | Comparação honesta, não só "porque pediram no requisito" |

## Escala

- **AdventureWorks**: 31.465 pedidos, 121.317 itens de pedido, 19.972 pessoas
- **Olist**: 99.441 pedidos, ~738 mil pontos de geolocalização
- **18 modelos de staging**, **81 testes dbt**, **4 DAGs no Airflow**

## Resultados

- **Migração de view legada validada 1:1** — a view com XQuery/XML nativo do
  SQL Server virou `regexp_extract` no dbt, batendo linha a linha com a
  original (19.972 linhas, incluindo os 1.488 stubs).
- **Tuning com antes/depois medido** — predicado não-sargável reescrito para
  range + índice de apoio: **686 → 49 leituras lógicas**; Key Lookup
  eliminado com índice covering: **330 → 4**.
- **Benchmark Pandas × PySpark** — mesma transformação, ~6M linhas: Pandas
  **~3,3× mais rápido**. O README explica por que esse era o resultado
  esperado nesse volume.
- **Governança testada no motor** — `sa` vê `Ken Sánchez`, o login sem
  `UNMASK` vê `K*** S***`; a máscara é reaplicada na Gold porque não viaja
  com a extração.
- **CI a cada push** — `dbt parse`, lint de SQL e Python, scan de segredo e
  audit de dependência, sem subir o stack Docker.

## Decisões técnicas que valem uma conversa em entrevista

Cada uma dessas tem um "porquê" testado contra o ambiente real, não só
decidido no papel — detalhes completos em [`docs/progresso.md`](docs/progresso.md).

- **Migração de XML/XQuery pra regex no dbt** — a view legada
  `Sales.vPersonDemographics` usa `.nodes()/.value()` do T-SQL pra
  espremer um XML column. DuckDB não tem XQuery; como o schema do XML é
  fixo e conhecido, migrei pra `regexp_extract`, documentado como
  trade-off intencional e validado 1:1 contra a view original
  (19.972 linhas).
- **Backfill do câmbio em duas janelas** — a extração original só
  cobria 2020+; os pedidos do AdventureWorks vão de 2011 a 2014, os do
  Olist de 2016 a 2018. Corrigido com backfill em duas janelas pra
  respeitar o limite de ~10 anos da API do BCB.
- **Pandas venceu o PySpark, de propósito** — no volume de teste
  (~6M linhas), Pandas foi ~3,3× mais rápido. Não é bug: é o overhead
  fixo de subir a JVM do Spark não se pagando nesse volume. Saber
  quando **não** usar Spark é tão sênior quanto saber usar.
- **Masking não viaja com a extração** — Dynamic Data Masking real no
  SQL Server só protege quem consulta o banco direto. Uma vez extraído
  pro Parquet, o dado chega em texto puro — por isso o masking é
  reaplicado de novo na camada Gold, separadamente. Detalhes em
  [`docs/governanca.md`](docs/governanca.md).
- **Índice sozinho não ajuda predicado não-sargável** — `WHERE
  YEAR(OrderDate) = 2013` continua em scan mesmo com índice em
  `OrderDate`; só reescrever pro formato de range (`>= AND <`) *com*
  índice de apoio vira seek de verdade (686 → 49 leituras lógicas).
  Detalhes em [`docs/tuning_sql_server.md`](docs/tuning_sql_server.md).
- **ProductID mais frequente não é o melhor caso de teste pra Key
  Lookup** — com um valor muito comum (3,9% da tabela), o otimizador
  prefere scan a somar milhares de leituras aleatórias. O cenário de
  Key Lookup só aparece de verdade com um valor seletivo (0,09%).

## Como rodar

> **Pré-requisitos**: Docker + Docker Compose, ~8GB de RAM livres,
> Python 3.12+. Testado em Windows. Ver [`docs/setup.md`](docs/setup.md)
> pra ajustes de ambiente com pouca RAM.

```bash
git clone https://github.com/lsantos-data/legacy-to-lakehouse.git
cd legacy-to-lakehouse

cp .env.example .env
```

**Gere uma `FERNET_KEY` válida** (o placeholder do `.env.example` não é
uma chave válida — o Airflow não sobe sem isso) e cole no `.env`:
```bash
python -c "import base64,os; print(base64.urlsafe_b64encode(os.urandom(32)).decode())"
```

**Baixe os dados de origem** (obrigatório — sem isso os bancos sobem
vazios) e siga os passos de restore em
[`docs/setup.md`](docs/setup.md#carga-de-dados-de-origem):
- Backup do AdventureWorks em `sources/sqlserver_backup/`
- CSVs do Olist (Kaggle) em `sources/olist_csv/`
- `scripts/restore_adventureworks.sql` e `scripts/load_olist_to_mysql.py`

```bash
docker compose up airflow-init   # só no 1º boot
docker compose up -d
```

Airflow sobe em `http://localhost:8080`. As DAGs de extração rodam sob
demanda via `bronze_pipeline_master` (schedule `@daily`). Detalhes de
troubleshooting e ajustes pra ambiente com pouca RAM em
[`docs/setup.md`](docs/setup.md).

Pra rodar as transformações dbt localmente (fora do Airflow):
```bash
pip install -r requirements-dbt.txt

# carrega as credenciais do .env pro shell (PowerShell):
Get-Content .env | ForEach-Object { if ($_ -match '^(.*?)=(.*)$') { [System.Environment]::SetEnvironmentVariable($matches[1], $matches[2]) } }

cd dbt_project
dbt deps
dbt run
dbt test
```

## Estrutura do repositório

```
ingestion/       # scripts de extração (SQL Server, MySQL, API BCB) → Bronze
dags/            # 4 DAGs do Airflow
dbt_project/     # staging (Silver) + marts (Gold), testes, macros
quality/         # checagem de qualidade na Bronze (Great Expectations)
benchmark/       # comparação Pandas vs PySpark
sql/             # scripts de governança e tuning no SQL Server (fonte)
docs/            # decisões técnicas detalhadas, fase a fase
```

## Documentação detalhada

- [`docs/progresso.md`](docs/progresso.md) — decisão por decisão, fase a fase, com números reais
- [`docs/governanca.md`](docs/governanca.md) — masking, PII, RBAC
- [`docs/tuning_sql_server.md`](docs/tuning_sql_server.md) — índices, planos de execução, antes/depois

---

Construído por [Lucas Santos](https://github.com/lsantos-data) como
projeto de portfólio — todo o dado usado é sintético ou público
(AdventureWorks, dataset Olist no Kaggle, API pública do Banco Central).

## Licença

Código sob licença [MIT](LICENSE). Os dados de origem não são
redistribuídos por este repositório (`sources/` é gitignored) — o
dataset Olist é [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/)
(uso não-comercial) e o AdventureWorks é um sample público da Microsoft.
