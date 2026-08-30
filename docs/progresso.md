# Progresso do projeto — status e decisões

Atualizado após Fase 7. Serve como material de consulta e de preparação
pra entrevista — cada decisão aqui tem um "porquê" que vale saber
explicar de cabeça.

## Onde estamos

| Fase | Status | Commit(s) |
|---|---|---|
| 0 — Ambiente local | ✅ | `78553d0` |
| 1 — Extração → Bronze | ✅ | `707a3a2`, `9adcbdc` |
| 2 — Orquestração (Airflow) | ✅ | `d6f1e9d`, `46f4350` |
| 3 — dbt + Silver + migração de view legada | ✅ | `4fcfaa5`, `9214e35` |
| 4 — Gold (marts de negócio) | ✅ | `ee0e483`, `7e28243` |
| 5 — Benchmark Pandas vs PySpark | ✅ | `92e2d89` |
| 6 — Qualidade de dados (dbt tests + docs + Great Expectations) | ✅ | `ccb0db3`, `321330a` |
| 7 — Governança (masking real + inventário de PII) | ✅ | `1a543e1` |
| 8 — Tuning de performance no SQL Server | 🔜 próxima |

## O que existe hoje, de fato

**Fontes:** AdventureWorks restaurado no SQL Server (6 tabelas extraídas:
`Sales.SalesOrderHeader/Detail/Customer`, `Person.Person/EmailAddress`,
`Production.Product`) + Olist carregado no MySQL (9 tabelas) + API do
Banco Central (séries SGS `usd_brl`/`eur_brl`).

**Orquestração:** 4 DAGs no Airflow — 3 extratoras (`schedule=None`,
disparadas só pela mestre) + `bronze_pipeline_master` (`@daily`,
`max_active_runs=1`, dispara as 3 em paralelo e espera todas terminarem).

**Camada Bronze:** Parquet particionado por data no MinIO
(`{bucket}/{source}/{table}/dt=YYYY-MM-DD/`), simulando S3.

**Camada Silver:** 17 modelos de staging em dbt-duckdb (6 SQL Server + 9
MySQL + 2 do BCB, `stg_api_bcb__usd_brl`/`eur_brl`, adicionados na Fase
4 pra alimentar a ponte de câmbio), lendo o Parquet direto do MinIO via
`httpfs` — sem carregar dado em lugar nenhum antes de transformar. Todos
com deduplicação
(`qualify row_number() over (partition by pk order by dt desc) = 1`),
porque o Bronze acumula múltiplas fotos por partição de data.

**Migração de SQL legado:** a view `Sales.vPersonDemographics` (XQuery
nativo do SQL Server, shred de uma coluna XML) foi portada pra um modelo
dbt (`int_sqlserver__person_demographics`) usando regex — decisão
documentada no próprio SQL: regex é válido aqui porque o XML segue
schema fixo e conhecido, não seria a escolha certa pra XML arbitrário.
Contagem bate 1:1 com a view original (19.972 linhas, incluindo os 1.488
"stubs" sem pesquisa respondida — fidelidade à migração, não filtro de
negócio disfarçado).

**Camada Gold:** dois conjuntos de marts separados — AdventureWorks
(`dim_customers_sqlserver`, `dim_products_sqlserver`,
`fct_sales_order_items_sqlserver`) e Olist (`dim_customers_olist`,
`dim_products_olist`, `fct_order_items_olist`) — mais uma ponte de
câmbio (`stg_api_bcb__usd_brl/eur_brl`, `mart_exchange_rates_daily`,
`mart_revenue_usd_comparison`) que converte a receita do Olist (BRL)
pra USD e compara mês a mês com o AdventureWorks. Não foi feito um fato
único misturando os dois — são negócios fictícios diferentes, com grãos
e moedas diferentes; forçar um fato comum seria modelagem artificial.

**Benchmark Pandas vs PySpark:** mesma transformação (dedup + média de
lat/lng por prefixo de CEP) rodada sobre a tabela `geolocation` do
Olist (~6M linhas brutas, 720.154 após dedup, 19.015 no resultado —
contagens idênticas nos dois motores, validando que é a mesma
transformação). Pandas: 19,85s / 557 MB de RSS. PySpark local: 66s /
96 MB de RSS no driver (mas essa memória não é comparável 1:1 — o
Spark distribui o trabalho pra processos executores separados que não
entram nessa medição; o Pandas, ao contrário, segura tudo no processo
principal). Resultado: Pandas ~3,3× mais rápido nesse volume — esperado,
já que o overhead fixo de subir a JVM do Spark só se paga em volumes
bem maiores que cabem mal (ou não cabem) na RAM de um processo só.

**Testes e documentação (Fase 6):** 74 testes dbt (PK/FK em todos os 17
staging + marts, `dbt_utils` pra chave composta em `fct_order_items_olist`,
um teste customizado validando que `line_total` bate com o cálculo
`qtd * preço * (1 - desconto)`, não só que não é nulo). Great
Expectations roda separado, sobre o Bronze bruto (não o Silver) — pegou
~25-30 linhas de `geolocation` geocodificadas fora do Brasil (erro
conhecido do dataset Olist), que o staging filtra na origem certa. As
duas camadas respondem perguntas diferentes: dbt testa a
*transformação*, GE testa o *dado que chegou hoje*. GE roda num venv
isolado (`uv`, Python 3.12 — GE 1.x ainda não tem wheel de numpy pra
3.14).

**Governança e PII (Fase 7):** Dynamic Data Masking real no SQL Server
(`email()`/`partial()`, sintaxe granular de `UNMASK` do SQL Server
2022) mais um login `governanca_analista` sem `UNMASK` pra provar que
funciona no motor, não só no papel. Achado real testando: sysadmin
(`sa`, usado pela extração) tem bypass **implícito** de DDM — vê dado
real com ou sem grant explícito, ao contrário do que a spec original
assumia (corrigido depois de validar contra o ambiente real). Como o
masking do SQL Server não viaja com a extração pro Parquet, a máscara é
reaplicada de novo na Gold (`dim_customers_sqlserver`, via macro
`mask_email`/`mask_name`) — a lição central da fase: masking é
propriedade de cada ponto de acesso, não do dado em si. Inventário de
PII automatizado via tag `meta.pii` no `schema.yml` + macro
`dbt run-operation pii_inventory`. RBAC multiusuário de verdade fica só
no SQL Server (fonte); no DuckDB/dbt local não existe usuário real pra
simular isso — documentado como limite conhecido do ambiente, não
lacuna escondida.

## Decisões técnicas que valem citar em entrevista

- **Ambiente 100% local, custo zero** — Docker Compose com SQL Server,
  MySQL, MinIO e Airflow, rodando numa máquina com RAM limitada (WSL2
  restrito a 6 GB). Isso forçou trade-offs reais: `LocalExecutor` em vez
  de `Celery`, `mem_limit` por container, timeouts de healthcheck
  ajustados — tudo documentado, não escondido.
- **Watermark de extração incremental migrou de arquivo local pra
  Airflow Variables** entre a Fase 1 e a Fase 2, porque scripts rodando
  fora do container e DAGs rodando dentro tinham estados diferentes.
  Migração validada sobrevivendo a um `docker compose down/up` (prova
  que o estado não está preso ao filesystem do container).
- **`pymssql` em vez de `pyodbc`** pra conexão com SQL Server — evita
  depender do driver ODBC da Microsoft instalado no host.
- **Cliente MinIO usa a lib `minio`, não `boto3`** — decisão de manter
  consistência com o que já estava implementado, mesmo o `boto3` estando
  disponível (é dependência transitiva do provider AWS oficial do
  Airflow).
- **dbt-duckdb em vez de um warehouse tradicional** — o DuckDB lê Parquet
  direto do MinIO via `httpfs`/S3, sem etapa de carga. Simula o
  comportamento de um warehouse colunar (Snowflake/BigQuery) sem custo.
- **Backfill do BCB em duas janelas** — a extração original só cobria
  2020+, mas os pedidos do AdventureWorks vão de 2011 a 2014 e do Olist
  de 2016 a 2018 (zero sobreposição com 2020+). Corrigido com um modo de
  backfill que aceita `--start`/`--end` e não avança o watermark, em
  duas janelas pra respeitar o limite de ~10 anos da API do BCB (acima
  disso ela responde 406).
- **Benchmark Pandas vs PySpark em processos separados, não um script
  só** — evita que memória residual de um motor contamine a medição do
  outro. Os arquivos Parquet são baixados uma única vez pro disco local
  antes de comparar, isolando a variável medida (motor de processamento)
  da variável de I/O de rede.
- **Masking reaplicado na Gold, separado do masking do SQL Server** —
  DDM na fonte só protege quem consulta o SQL Server direto; o Parquet
  extraído pro Bronze tem o dado real, então a máscara precisa ser
  reaplicada na camada que os consumidores de fato leem (Gold), não só
  na origem.
- **RBAC simulado só onde é real** — SQL Server tem usuários de verdade
  (`governanca_analista` vs `sa`), então o RBAC ali é real, testado no
  motor. DuckDB é embutido, sem conceito de usuário — não dá pra simular
  RBAC lá sem inventar algo que não corresponde a nada de produção;
  documentado como limite do ambiente em vez de forçar uma simulação
  falsa.

## O que ainda falta (fases futuras)

- **Fase 8** — tuning de performance no SQL Server.
- **Fase 9** — CI (GitHub Actions) e portfólio final.
