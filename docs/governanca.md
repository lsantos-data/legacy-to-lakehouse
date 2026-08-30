# Governança de dados — Fase 7

## Onde tem PII no projeto

| Origem | Campo | Tipo | Mascarado no SQL Server? | Mascarado no Gold? |
|---|---|---|---|---|
| AdventureWorks (`Person.EmailAddress`) | `EmailAddress` | email | Sim (DDM, `email()`) — mas `sysadmin` ve real | Sim (`mask_email`) |
| AdventureWorks (`Person.Person`) | `FirstName` | nome | Sim (DDM, `partial`) — mas `sysadmin` ve real | Sim (`mask_name`) |
| AdventureWorks (`Person.Person`) | `LastName` | nome | Sim (DDM, `partial`) — mas `sysadmin` ve real | Sim (`mask_name`) |

Rode `dbt run-operation pii_inventory` pra ver essa tabela gerada
automaticamente a partir das tags `meta.pii` do projeto (fonte de
verdade fica no `schema.yml`, não neste documento — se um campo novo de
PII entrar, marca lá e o inventário atualiza sozinho).

Olist não entra nessa lista: o dataset público já vem com
`customer_unique_id` como hash, sem nome/email/CPF — não há PII real
nele.

## A decisão central: masking não viaja com a extração

O SQL Server tem Dynamic Data Masking real (`sql/fase7_data_masking.sql`)
aplicado direto nas colunas de origem — quem consulta o banco sem
permissão `UNMASK` vê o dado mascarado, de verdade, no nível do motor.

Mas isso só protege quem consulta o **SQL Server diretamente**. A
extração da Fase 1 (`pymssql`) lê a coluna como o login dela enxerga —
e o login usado é o `sa`, que é membro de `sysadmin`. **`sysadmin` tem
`UNMASK` implícito no SQL Server 2022** (não precisa de `GRANT` — e o
`GRANT UNMASK ... TO [sa]` nem funcionaria, porque `sa` é login de
servidor, mapeia pra `dbo` dentro do banco). Então a extração continua
trazendo o dado real, validado na Fase 7. Ou seja: **o Parquet no
Bronze tem o dado real, sem máscara**.

> Em produção o login de extração NÃO seria `sysadmin` — seria um
> principal dedicado com `GRANT UNMASK` **granular** só nas colunas que
> ele precisa (`GRANT UNMASK ON Person.EmailAddress(EmailAddress) TO
> [svc_extracao]`). Aí a proteção seria real também pra quem extrai, e
> o `GRANT` explícito faria diferença.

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
