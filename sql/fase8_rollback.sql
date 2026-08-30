-- Reverte tudo que a Fase 8 criou. Nao apaga dado de negocio real —
-- so os indices novos e a tabela sintetica de benchmark.

USE AdventureWorks2022;
GO

DROP TABLE IF EXISTS Sales.SalesOrderDetail_Big;
GO

DROP INDEX IF EXISTS IX_SalesOrderHeader_OrderDate ON Sales.SalesOrderHeader;
GO
DROP INDEX IF EXISTS IX_SalesOrderDetail_ProductID_Covering ON Sales.SalesOrderDetail;
GO
