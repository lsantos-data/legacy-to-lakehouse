-- Passo 1: rode SÓ este SELECT primeiro para descobrir os nomes lógicos
-- dos arquivos dentro do seu .bak (eles variam por versão do AdventureWorks).
-- Ajuste o nome do arquivo .bak abaixo conforme o que você baixou.

RESTORE FILELISTONLY
FROM DISK = '/var/opt/mssql/backup/AdventureWorks2022.bak';

-- Passo 2: copie os valores da coluna LogicalName do resultado acima e
-- ajuste os dois MOVE abaixo (normalmente algo como 'AdventureWorks2022_Data'
-- e 'AdventureWorks2022_Log', mas confirme com o resultado do passo 1).
-- Depois disso, rode só o RESTORE DATABASE.

RESTORE DATABASE AdventureWorks2022
FROM DISK = '/var/opt/mssql/backup/AdventureWorks2022.bak'
WITH MOVE 'AdventureWorks2022_Data' TO '/var/opt/mssql/data/AdventureWorks2022.mdf',
     MOVE 'AdventureWorks2022_Log' TO '/var/opt/mssql/data/AdventureWorks2022.ldf',
     STATS = 5;
GO

-- Passo 3: valide
USE AdventureWorks2022;
GO
SELECT COUNT(*) AS total_pedidos FROM Sales.SalesOrderHeader;
