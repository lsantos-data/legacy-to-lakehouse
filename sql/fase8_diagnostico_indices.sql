-- Fase 8 — Passo 0 (obrigatorio, rode ANTES dos cenarios): inventario
-- real dos indices que ja existem nas tabelas que vamos tunar. O
-- AdventureWorks de fabrica ja vem com varios indices — nao dá pra
-- assumir "nao tem indice em ProductID" so porque um tutorial generico
-- assume isso. Rode e leve o resultado real pros cenarios 1 e 2.

USE AdventureWorks2022;
GO

SELECT
    t.name  AS tabela,
    i.name  AS indice,
    i.type_desc,
    STRING_AGG(c.name, ', ') WITHIN GROUP (ORDER BY ic.key_ordinal) AS colunas_chave
FROM sys.indexes i
JOIN sys.tables t ON t.object_id = i.object_id
JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.is_included_column = 0
JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE t.name IN ('SalesOrderHeader', 'SalesOrderDetail')
GROUP BY t.name, i.name, i.type_desc
ORDER BY t.name, i.name;
GO

-- Contagem de linhas real (pra saber se os cenarios fazem sentido no
-- volume que tem hoje).
SELECT 'SalesOrderHeader' AS tabela, COUNT(*) AS linhas FROM Sales.SalesOrderHeader
UNION ALL
SELECT 'SalesOrderDetail', COUNT(*) FROM Sales.SalesOrderDetail;
GO

-- ProductID com mais linhas em SalesOrderDetail — usar esse no
-- Cenario 2, pra o efeito do key lookup ser visivel.
SELECT TOP 5 ProductID, COUNT(*) AS n_linhas
FROM Sales.SalesOrderDetail
GROUP BY ProductID
ORDER BY COUNT(*) DESC;
GO

-- Compatibility level — GENERATE_SERIES (usado no Cenario 3) exige
-- >= 160. Um banco restaurado de backup mantem o compatibility level
-- que veio no .bak, nao sobe sozinho so por rodar numa instancia 2022.
-- Se der menor que 160, rode o ALTER abaixo (comentado) ANTES do
-- Cenario 3 — e documente que precisou, e qual era o valor original.
SELECT compatibility_level
FROM sys.databases
WHERE name = 'AdventureWorks2022';
GO
-- ALTER DATABASE AdventureWorks2022 SET COMPATIBILITY_LEVEL = 160;
GO
