-- Cenario 1 — predicado nao-sargavel (funcao em cima da coluna filtrada
-- impede o otimizador de usar um seek, mesmo que exista indice).
--
-- CONDICIONAL ao diagnostico (fase8_diagnostico_indices.sql): confirmado
-- que Sales.SalesOrderHeader NAO tem indice em OrderDate de fabrica
-- (so PK em SalesOrderID + IX em CustomerID/SalesPersonID). Entao os 5
-- passos rodam na ordem.

USE AdventureWorks2022;
GO
SET STATISTICS IO, TIME ON;
GO

-- Passo A — NAO sargavel, SEM indice em OrderDate (estado de fabrica).
-- Anote: tipo de scan no plano, leituras logicas, tempo.
SELECT SalesOrderID, OrderDate, TotalDue
FROM Sales.SalesOrderHeader
WHERE YEAR(OrderDate) = 2013;
GO

-- Passo B — SARGAVEL (range em vez de funcao), ainda SEM indice.
-- Se o numero de leituras logicas for igual ao Passo A, e a prova de
-- que o predicado sozinho nao muda nada sem indice de apoio.
SELECT SalesOrderID, OrderDate, TotalDue
FROM Sales.SalesOrderHeader
WHERE OrderDate >= '2013-01-01' AND OrderDate < '2014-01-01';
GO

-- Passo C — cria o indice de apoio (so faz sentido pro predicado
-- sargavel do Passo B — indice nao ajuda WHERE YEAR(OrderDate)=N,
-- porque o otimizador nao consegue fazer seek numa expressao).
CREATE NONCLUSTERED INDEX IX_SalesOrderHeader_OrderDate
    ON Sales.SalesOrderHeader (OrderDate)
    INCLUDE (TotalDue);
GO

-- Passo D — mesma query sargavel do Passo B, AGORA com indice.
-- Compare leituras logicas com o Passo B: essa e a diferenca real que
-- o indice fez.
SELECT SalesOrderID, OrderDate, TotalDue
FROM Sales.SalesOrderHeader
WHERE OrderDate >= '2013-01-01' AND OrderDate < '2014-01-01';
GO

-- Passo E — a query NAO sargavel de novo, AGORA com indice em OrderDate.
-- Espera-se que continue fazendo scan (nao seek) — essa e a prova de
-- que "ter indice" nao basta se o predicado nao deixa o otimizador
-- usar ele. Sargavel + indice juntos, nao um ou outro.
SELECT SalesOrderID, OrderDate, TotalDue
FROM Sales.SalesOrderHeader
WHERE YEAR(OrderDate) = 2013;
GO

SET STATISTICS IO, TIME OFF;
GO
