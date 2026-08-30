# Tuning de performance — SQL Server (Fase 8)

## Por que os números aqui não são "500x mais rápido"

O AdventureWorks restaurado é pequeno de propósito (~31 mil linhas em
`SalesOrderHeader`, ~121 mil em `SalesOrderDetail`) — não é o volume
que justificaria um ganho dramático de tempo por si só. O que os
Cenários 1 e 2 provam é o **diagnóstico**: leitura de plano de
execução, leituras lógicas (`SET STATISTICS IO`), diferença entre scan
e seek, e por que um predicado não-sargável neutraliza um índice que
existe. O Cenário 3 usa uma tabela **sintética** (gerada a partir do
AdventureWorks só pra ter volume) exatamente pra mostrar o ganho em
tempo de parede também — deixado claro que é sintético, não inventado
como se fosse dado real.

## Diagnóstico inicial (`sql/fase8_diagnostico_indices.sql`)

**Índices de fábrica:**

| Tabela | Índice | Tipo | Colunas-chave |
|---|---|---|---|
| SalesOrderHeader | PK_SalesOrderHeader_SalesOrderID | CLUSTERED | SalesOrderID |
| SalesOrderHeader | IX_SalesOrderHeader_CustomerID | NONCLUSTERED | CustomerID |
| SalesOrderHeader | IX_SalesOrderHeader_SalesPersonID | NONCLUSTERED | SalesPersonID |
| SalesOrderHeader | AK_..._rowguid / AK_..._SalesOrderNumber | NONCLUSTERED | rowguid / SalesOrderNumber |
| SalesOrderDetail | PK_SalesOrderDetail_SalesOrderID_SalesOrderDetailID | CLUSTERED | SalesOrderID, SalesOrderDetailID |
| SalesOrderDetail | **IX_SalesOrderDetail_ProductID** | NONCLUSTERED | ProductID (**sem INCLUDE**) |
| SalesOrderDetail | AK_..._rowguid | NONCLUSTERED | rowguid |

- **Não existe** índice em `SalesOrderHeader.OrderDate` → Cenário 1 roda os 5 passos.
- **Existe** `IX_SalesOrderDetail_ProductID`, **não-covering** → Cenário 2 parte de Seek + Key Lookup (não scan).

**Contagem:** SalesOrderHeader 31.465 · SalesOrderDetail 121.317.

**ProductID mais frequente:** 870 (4.688 linhas). *Não usado no Cenário 2* — ver ajuste abaixo.

**`compatibility_level` = 160** — já estava em 160 (o `.bak` do AdventureWorks2022 vem assim). `GENERATE_SERIES` funcionou sem `ALTER DATABASE`. Não precisou mexer.

## Cenário 1 — Predicado sargável × não-sargável

| Passo | Predicado | Índice em OrderDate? | Plano | Leituras lógicas | CPU / decorrido |
|---|---|---|---|---|---|
| A | `YEAR(OrderDate) = 2013` | Não | Clustered Index Scan (PK) | **686** | 37 ms / 34 ms |
| B | `OrderDate >= '2013-01-01' AND < '2014-01-01'` | Não | Clustered Index Scan (PK) | **686** | 24 ms / 26 ms |
| D | `OrderDate >= ... AND < ...` | **Sim** | **Index Seek** (IX_SalesOrderHeader_OrderDate) | **49** | 12 ms / 14 ms |
| E | `YEAR(OrderDate) = 2013` | Sim | **Index Scan** (IX_...OrderDate) — filtro residual `datepart(year,...)=2013` | **104** | 32 ms / 32 ms |

**Leitura:**
- **B vs A: 686 = 686.** Reescrever o predicado pra sargável (range em vez de `YEAR()`) **não muda nada sozinho** — sem índice de apoio, os dois fazem full clustered scan.
- **D vs B: 686 → 49 (~14x menos).** Aí sim: predicado sargável **+** índice → Index Seek de verdade.
- **E vs D: 104 (scan) vs 49 (seek).** Mesmo com o índice em `OrderDate` presente, `WHERE YEAR(OrderDate)=2013` **não consegue fazer seek** — o otimizador não seeka numa expressão em cima da coluna. Ele faz *scan do índice estreito* (104 páginas < 686 do clustered, por isso menos que o Passo A), mas continua **scan, não seek**. Prova: sargável + índice são necessários **juntos**, não um ou outro.

## Cenário 2 — Key Lookup × índice covering

**Ajuste vs. plano original:** o prompt pedia "o ProductID mais frequente" (870). Mas com 870 (4.688 linhas ≈ 3,9% da tabela) o otimizador escolhe **Clustered Index Scan**, não Seek + Key Lookup — acima do *tipping point*, 4.688 key lookups (I/O aleatório) custam mais que um scan sequencial. Pra o Key Lookup **aparecer**, o filtro tem que ser **seletivo**. Usei **ProductID = 817 (104 linhas, ~0,09%)**.

| Passo | Índice | Plano | Leituras lógicas | CPU |
|---|---|---|---|---|
| A (antes) | IX_SalesOrderDetail_ProductID (não-covering) | Nested Loops → Index Seek (IX_ProductID) + **Clustered Index Seek = Key Lookup** | **330** | 12 ms |
| C (depois) | IX_SalesOrderDetail_ProductID_Covering (`INCLUDE SalesOrderDetailID, OrderQty, UnitPrice, LineTotal`) | **Index Seek puro** (sem Nested Loops, sem Key Lookup) | **4** | 0 ms |

**Leitura:** O Key Lookup custava ~326 leituras extras (330 → 4) pra buscar `OrderQty/UnitPrice/LineTotal` linha a linha no clustered index. Com o índice covering (todas as colunas do SELECT no INCLUDE), o motor resolve tudo no próprio índice — **~82x menos leituras**.

## Cenário 3 — Volume sintético (`SalesOrderDetail_Big`, 3.639.510 linhas)

Tabela gerada com `SELECT INTO ... CROSS JOIN GENERATE_SERIES(1, 30)` (121.317 × 30). É um **heap** (`SELECT INTO` não cria índice nenhum). ProductID = 817.

| Passo | Índice | Plano | Leituras lógicas | Decorrido |
|---|---|---|---|---|
| A (antes) | Nenhum | **Table Scan** (heap, paralelo — scan count 5) | **33.391** | **974 ms** |
| C (depois) | IX_SalesOrderDetailBig_ProductID (`INCLUDE LineTotal`) | **Index Seek** + Stream Aggregate | **18** | **~0 ms** (< 1 ms) |

**Leitura:** `SUM(LineTotal) WHERE ProductID = 817` passou de **~974 ms (varrendo 3,6M linhas)** pra **sub-milissegundo** (seek direto nas ~3.120 linhas que interessam). 33.391 → 18 leituras. É o mesmo princípio dos Cenários 1 e 2, mas agora o ganho aparece no **relógio de parede**, não só em leituras lógicas.

> Custo do índice: o `CREATE INDEX` em `SalesOrderDetail_Big` levou **~23 s** (ordenar 3,6M linhas numa instância com RAM limitada a 2 GB). Índice não é de graça — cada `INSERT/UPDATE/DELETE` também paga pra manter ele.

## Decisões e trade-offs

- **Cenário 1**: `IX_SalesOrderHeader_OrderDate` inclui `TotalDue` (covering pro SELECT do cenário) — mostra seek sem key lookup de brinde.
- **Cenário 2**: mantive `IX_SalesOrderDetail_ProductID` (fábrica) **junto** com o novo covering, de propósito, pra deixar antes/depois auditável lado a lado. **Em produção**: avaliaria dropar o antigo e recriar só o covering (cada índice extra tem custo de escrita).
- **Cenário 2**: usei ProductID **seletivo** (817), não o mais frequente (870) — Key Lookup só aparece quando o filtro é seletivo o suficiente pro otimizador preferir seek+lookup a um scan.
- `SalesOrderDetail_Big` é artefato de benchmark: **não** está em `ingestion/common/config.py`, **não** é extraída pelo pipeline.
- Reversível via `sql/fase8_rollback.sql` (dropa os 2 índices novos + a tabela sintética; não toca em dado de negócio real).

## Estado final aplicado na fonte

- `IX_SalesOrderHeader_OrderDate` (novo) — mantido
- `IX_SalesOrderDetail_ProductID_Covering` (novo) — mantido
- `Sales.SalesOrderDetail_Big` + `IX_SalesOrderDetailBig_ProductID` — mantidos (rollback disponível)
- `compatibility_level` — inalterado (160)
