-- Cenario 3 — tabela SINTETICA, so pra volume.
--
-- Sales.SalesOrderDetail tem ~121 mil linhas — pequeno demais pra
-- mostrar diferenca de TEMPO (segundos) de forma confiavel, so de
-- leituras logicas. Aqui multiplicamos o volume artificialmente com
-- GENERATE_SERIES (funcao nova do SQL Server 2022) so pra ter uma
-- tabela grande o suficiente pra um antes/depois em tempo real, nao so
-- em plano de execucao.
--
-- Diagnostico: compatibility_level ja e 160, GENERATE_SERIES funciona
-- sem ALTER DATABASE. ProductID = 817.
--
-- IMPORTANTE: Sales.SalesOrderDetail_Big e um artefato de benchmark,
-- NAO faz parte do pipeline (nao esta na lista de tabelas extraidas em
-- ingestion/common/config.py, nao deve ser adicionada la). Fica claro
-- no nome (_Big) que nao e uma tabela de negocio real.

USE AdventureWorks2022;
GO

DROP TABLE IF EXISTS Sales.SalesOrderDetail_Big;
GO

-- Multiplica por 30x (~121k * 30 = ~3,6 milhoes de linhas). Ajuste o
-- 30 se quiser mais/menos volume — o objetivo e so passar de alguns
-- segundos de scan, nao um numero magico.
SELECT
    CAST(d.SalesOrderDetailID AS bigint) * 100 + s.value AS SalesOrderDetailID,
    d.SalesOrderID,
    d.ProductID,
    d.OrderQty,
    d.UnitPrice,
    d.UnitPriceDiscount,
    d.LineTotal
INTO Sales.SalesOrderDetail_Big
FROM Sales.SalesOrderDetail d
CROSS JOIN GENERATE_SERIES(1, 30) s;
GO

SELECT COUNT(*) AS linhas_geradas FROM Sales.SalesOrderDetail_Big;
GO

SET STATISTICS IO, TIME ON;
GO

-- Passo A — ANTES, sem nenhum indice na tabela sintetica alem do que
-- SELECT INTO cria por padrao (nenhum — SELECT INTO nao cria indices).
-- Espera-se table scan e tempo em segundos.
SELECT SUM(LineTotal) AS receita_total
FROM Sales.SalesOrderDetail_Big
WHERE ProductID = 817;
GO

-- Passo B — cria indice.
CREATE NONCLUSTERED INDEX IX_SalesOrderDetailBig_ProductID
    ON Sales.SalesOrderDetail_Big (ProductID)
    INCLUDE (LineTotal);
GO

-- Passo C — DEPOIS. Espera-se index seek e tempo em milissegundos.
SELECT SUM(LineTotal) AS receita_total
FROM Sales.SalesOrderDetail_Big
WHERE ProductID = 817;
GO

SET STATISTICS IO, TIME OFF;
GO
