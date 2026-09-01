# Progresso do projeto — status e decisões

Atualizado após Fase 10. Serve como material de consulta e de preparação
pra entrevista — cada decisão aqui tem um "porquê" que vale saber
explicar de cabeça.

> **Nota sobre os hashes de commit deste documento**: os commits das
> Fases 0–8 foram reescritos com `git filter-repo` (Fase 9, parte 3/3)
> pra corrigir a identidade dos 3 commits mais antigos, que tinham
> saído com um e-mail errado (default de sessão do agente, não o e-mail
> real do autor). Os hashes abaixo já são os finais, pós-rewrite — não
> vão mudar de novo.

## Onde estamos

| Fase | Status | Commit(s) |
|---|---|---|
| 0 — Ambiente local | ✅ | `9b8c417` |
| 1 — Extração → Bronze | ✅ | `dce2900`, `5a97f1c` |
| 2 — Orquestração (Airflow) | ✅ | `d0c690f`, `27c4ab7` |
| 3 — dbt + Silver + migração de view legada | ✅ | `12b67ed`, `f167dc3` |
| 4 — Gold (marts de negócio) | ✅ | `767b3ac`, `1758174` |
| 5 — Benchmark Pandas vs PySpark | ✅ | `7b07276` |
| 6 — Qualidade de dados (dbt tests + docs + Great Expectations) | ✅ | `d150eb2`, `732b9c1` |
| 7 — Governança (masking real + inventário de PII) | ✅ | `0d2ca78` |
| 8 — Tuning de performance no SQL Server | ✅ | `0c9dc34` |
| 9 — README + CI + identidade do git | ✅ | `58552b5`, `d7178e2`, `5fa0a4d` |
| 10 — Extra: mart vendedor/ano fiscal (long/tidy) | ✅ | `7ac917d` |

## O que existe hoje, de fato

**Fontes:** AdventureWorks restaurado no SQL Server (7 tabelas extraídas:
`Sales.SalesOrderHeader/Detail/Customer`, `Person.Person/EmailAddress`,
`Production.Product`, `Sales.SalesPerson`) + Olist carregado no MySQL (9 tabelas) + API do
Banco Central (séries SGS `usd_brl`/`eur_brl`).

**Orquestração:** 4 DAGs no Airflow — 3 extratoras (`schedule=None`,
disparadas só pela mestre) + `bronze_pipeline_master` (`@daily`,
`max_active_runs=1`, dispara as 3 em paralelo e espera todas terminarem).

**Camada Bronze:** Parquet particionado por data no MinIO
(`{bucket}/{source}/{table}/dt=YYYY-MM-DD/`), simulando S3.

**Camada Silver:** 18 modelos de staging em dbt-duckdb (7 SQL Server + 9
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

**Testes e documentação (Fase 6):** 81 testes dbt (PK/FK em todos os 18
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

**Extra: mart vendedor/ano fiscal (Fase 10):** migração da última view
legada identificada na Fase 3 (`Sales.vSalesPersonSalesByFiscalYears`),
que usa `PIVOT` — ano fiscal virando coluna. Reproduzir isso seria
reproduzir um anti-padrão: schema muda a cada ano novo, e ferramenta de
BI já pivota na hora de exibir. O mart ficou em formato longo/tidy (uma
linha por vendedor+ano) de propósito — decisão de modelagem, não
tradução mecânica. Exigiu voltar na Fase 1: `Sales.SalesPerson` nunca
tinha sido extraída (só existia como FK solta em `SalesOrderHeader`).
55 linhas, 17 vendedores, FY2011–2014, nomes mascarados (reaproveita o
`mask_name` da Fase 7).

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

Nada do roadmap original — as 9 fases fechadas, mais a Fase 10 (extra)
estão no ar. Ideias de próximos passos, se quiser continuar depois da
entrevista:

- CI "completo" (sobe o stack Docker de verdade e roda `dbt build`
  contra dado real) — documentado como decisão consciente de não fazer
  na Fase 9, pelo mesmo motivo de RAM da Fase 0.
- RBAC multiusuário real na camada Gold — hoje só existe no SQL Server
  (fonte); DuckDB local não tem usuário real pra simular isso
  (documentado na Fase 7).
- `Sales.vIndividualCustomer` (customer-360, precisa de mais 7 tabelas)
  — identificada na Fase 3, decisão consciente de não fazer: mais
  volume de tabelas, mas não acrescenta um argumento novo de entrevista
  além do que a Fase 10 já cobriu.
- 15 `MissingArgumentsPropertyInGenericTestDeprecation` (dbt 1.12) —
  os testes customizados em `_staging.yml`/`_gold.yml` usam a sintaxe
  antiga (kwargs direto, sem `arguments:`). Ainda não é erro, mas vira
  numa versão futura do dbt. Decisão consciente de não reescrever ~15
  blocos agora — baixo risco de quebra iminente, custo desproporcional
  ao benefício nesse momento do projeto.

## Bugs reais encontrados via smoke test de regressão pós-Fase 10

Depois que o projeto foi dado como "completo", rodei um smoke test
verificando as 10 fases contra o estado final do repo (não só cada
fase isolada no momento em que foi fechada). Achou um bug real:

- **DAG do BCB quebrado desde a Fase 4** — `extract_bcb_api_to_bronze.py`
  ganhou um `argparse` na Fase 4 (pro backfill com `--start`/`--end`),
  mas `dags/extract_bcb_api_dag.py` chamava `main()` sem argumento —
  dentro do Airflow (`LocalExecutor`), isso faz o `argparse` tentar ler
  `sys.argv` do próprio processo do scheduler e falhar
  (`unrecognized arguments: scheduler`). Passou despercebido porque o
  backfill da Fase 4 foi validado via CLI direto (`--start`/`--end`
  reais), nunca pelo caminho real do Airflow. O DAG irmão
  (`extract_sqlserver_dag.py`) já fazia `main([])` corretamente — só o
  do BCB nunca foi atualizado. Corrigido espelhando o padrão do DAG
  irmão.
