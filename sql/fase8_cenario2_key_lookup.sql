-- Cenario 2 — indice nao-covering causando Key Lookup.
--
-- AJUSTE vs plano original: o prompt pedia "o ProductID mais frequente"
-- (870, 4.688 linhas). MAS com 870 o otimizador escolhe Clustered Index
-- Scan, NAO Seek+Key Lookup — 870 e ~3,9% da tabela, acima do tipping
-- point onde 4.688 key lookups (I/O aleatorio) custam mais que um scan
-- sequencial. Pra o Key Lookup APARECER no plano, o filtro tem que ser
-- SELETIVO. Uso ProductID = 817 (104 linhas, ~0,09%): plano confirmado
-- Nested Loops + Index Seek (IX_SalesOrderDetail_ProductID) + Clustered
-- Index Seek (o key lookup).
--
-- Ja existe IX_SalesOrderDetail_ProductID (chave = ProductID, SEM
-- includes) de fabrica.

USE AdventureWorks2022;
GO
SET STATISTICS IO, TIME ON;
GO

-- Passo A — ANTES. IX_SalesOrderDetail_ProductID existe mas sem INCLUDE
-- das colunas do SELECT -> plano = Seek no IX + Key Lookup no clustered
-- pra buscar OrderQty/UnitPrice/LineTotal (uma leitura extra por linha).
SELECT SalesOrderDetailID, ProductID, OrderQty, UnitPrice, LineTotal
FROM Sales.SalesOrderDetail
WHERE ProductID = 817;
GO

-- Passo B — cria indice COVERING (inclui todas as colunas do SELECT,
-- entao o motor nao precisa mais voltar na tabela base pra buscar o
-- resto). NOTA (documentar no relatorio): ja existe
-- IX_SalesOrderDetail_ProductID sem essas colunas — em producao eu
-- avaliaria DROPAR o antigo e recriar como covering, em vez de manter
-- os dois (cada indice extra tem custo de escrita). Mantive os dois
-- aqui de proposito, so pra deixar o antes/depois auditavel lado a lado.
CREATE NONCLUSTERED INDEX IX_SalesOrderDetail_ProductID_Covering
    ON Sales.SalesOrderDetail (ProductID)
    INCLUDE (SalesOrderDetailID, OrderQty, UnitPrice, LineTotal);
GO

-- Passo C — DEPOIS. Mesma query — plano deve virar Index Seek puro,
-- sem Key Lookup. Compare leituras logicas com o Passo A.
SELECT SalesOrderDetailID, ProductID, OrderQty, UnitPrice, LineTotal
FROM Sales.SalesOrderDetail
WHERE ProductID = 817;
GO

SET STATISTICS IO, TIME OFF;
GO
