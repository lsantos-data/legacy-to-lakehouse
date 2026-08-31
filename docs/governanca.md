# Governança de dados — Fase 7 (tabela abaixo atualizada na Fase 10)

## Onde tem PII no projeto

| Origem | Campo | Tipo | Mascarado no SQL Server? | Mascarado no Gold? |
|---|---|---|---|---|
| AdventureWorks (`Person.EmailAddress`) | `EmailAddress` | email | Sim (DDM, `email()`) | Sim (`mask_email`) |
| AdventureWorks (`Person.Person`) | `FirstName` | nome | Sim (DDM, `partial`) | Sim (`mask_name`) |
| AdventureWorks (`Person.Person`) | `LastName` | nome | Sim (DDM, `partial`) | Sim (`mask_name`) |
| AdventureWorks (`Sales.SalesPerson` → nome do vendedor, Fase 10) | `salesperson_name` | nome | Sim — mesma coluna `Person.Person.FirstName/LastName` já mascarada na Fase 7, só acessada via `business_entity_id = sales_person_id` | Sim (`mask_name`, em `mart_salesperson_fiscal_year_sqlserver`) |

`dbt run-operation pii_inventory` retorna 7 linhas hoje (3 no Silver +
4 no Gold) — rode você mesmo pra conferir; esta tabela é só um retrato,
a fonte de verdade fica no `schema.yml` (se um campo novo de PII
entrar, marca lá e o inventário atualiza sozinho, sem precisar tocar
neste doc).

Olist não entra nessa lista: o dataset público já vem com
`customer_unique_id` como hash, sem nome/email/CPF — não há PII real
nele.

## A decisão central: masking não viaja com a extração

O SQL Server tem Dynamic Data Masking real (`sql/fase7_data_masking.sql`)
aplicado direto nas colunas de origem — quem consulta o banco sem
permissão `UNMASK` vê o dado mascarado, de verdade, no nível do motor.

Mas isso só protege quem consulta o **SQL Server diretamente**. A
extração da Fase 1 (`pymssql`) roda como `sa` — e sysadmin tem bypass
**implícito** de Dynamic Data Masking no SQL Server 2022 (testado no
ambiente real: `sa` via o dado real antes e depois de qualquer grant,
sem precisar de nada explícito — não é a mesma coisa que "db_owner/
sysadmin nunca são isentos", que é a suposição errada com que este
documento começou; ficou corrigida depois de validar). Ou seja: **o
Parquet no Bronze tem o dado real, sem máscara**, porque é assim que o
pipeline de extração — rodando como sysadmin — sempre vai enxergar a
fonte, com ou sem `UNMASK` explícito.

Em produção, o login de extração normalmente NÃO seria sysadmin — seria
um principal dedicado com `GRANT UNMASK` granular explícito só nas
colunas que ele precisa ler mascarado-como-real. Aqui, como a Fase 0
decidiu rodar tudo como `sa` (ambiente local, sem essa fricção), o
bypass do sysadmin já cobre — mas é uma diferença real entre este
ambiente local e como isso seria feito num banco de produção.

Por isso a máscara é reaplicada de novo, separadamente, na camada Gold
(`macros/pii_masking.sql`, usado em `dim_customers_sqlserver.sql`) — é
lá que a maioria dos consumidores (BI, análise, outros times) realmente
lê o dado. A conclusão prática: **masking não é uma propriedade do
dado, é uma propriedade de cada ponto de acesso** — precisa ser
reaplicado em cada camada que expõe o dado pra um consumidor diferente.

## O que este projeto NÃO simula, e por quê

DuckDB é embutido (in-process), não um servidor multiusuário — não
existe conceito de "login" ou `GRANT` real na camada de leitura do
Parquet via dbt-duckdb. Então RBAC de verdade, com usuários diferentes
tendo acesso diferente ao Gold, não é possível localmente sem inventar
uma camada extra artificial que não corresponderia a nada real.

Isso não é uma lacuna escondida — é um limite conhecido do ambiente,
documentado aqui de propósito (mesmo espírito da decisão de migrar o
XML pra regex na Fase 3: usar a ferramenta certa pro que dá pra fazer
de verdade, e documentar onde ela para). O equivalente em produção
seria: masking policies dinâmicas no Snowflake/BigQuery, ou Unity
Catalog no Databricks — ambos aplicam a mesma ideia (máscara por
política, não por cópia do dado) só que numa camada de warehouse que
tem usuários e grants de verdade.

O que É real aqui: o RBAC do SQL Server (`governanca_analista` vs
`sa`) — porque o SQL Server é um servidor de verdade, com usuários de
verdade.

## Validação manual

```sql
-- Como sa (deve ver o dado real):
sqlcmd -S localhost -U sa -P '<senha>' -d AdventureWorks2022 -Q ^
  "SELECT TOP 3 FirstName, LastName FROM Person.Person"

-- Como governanca_analista (deve ver mascarado):
sqlcmd -S localhost -U governanca_analista -P 'Analista#2026Local!' -d AdventureWorks2022 -Q ^
  "SELECT TOP 3 FirstName, LastName FROM Person.Person"
```

Cole o resultado dos dois no relatório — é a prova de que o masking
está funcionando de verdade, não só configurado.
