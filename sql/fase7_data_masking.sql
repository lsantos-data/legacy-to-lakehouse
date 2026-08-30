-- Fase 7 — Dynamic Data Masking + roles reais no AdventureWorks (fonte).
--
-- IMPORTANTE: ALTER TABLE ... ADD MASKED e so METADADO — nao reescreve
-- o dado fisico, nao trava a tabela por muito tempo, e e 100%
-- reversivel (ver fase7_data_masking_rollback.sql). Baixo risco.
--
-- Usa a sintaxe GRANULAR de UNMASK do SQL Server 2022
-- (GRANT UNMASK ON <tabela>(<coluna>) TO <principal>) — versoes
-- anteriores so tinham UNMASK a nivel de banco inteiro. Vale citar em
-- entrevista como feature especifica da versao.

USE AdventureWorks2022;
GO

-- 1. Aplica mascara nas colunas com PII -----------------------------
ALTER TABLE Person.EmailAddress
    ALTER COLUMN EmailAddress ADD MASKED WITH (FUNCTION = 'email()');
GO

ALTER TABLE Person.Person
    ALTER COLUMN FirstName ADD MASKED WITH (FUNCTION = 'partial(1, "***", 0)');
GO

ALTER TABLE Person.Person
    ALTER COLUMN LastName ADD MASKED WITH (FUNCTION = 'partial(1, "***", 0)');
GO

-- 2. Login usado pela extracao (Fase 1) = `sa`.
--    COMPORTAMENTO REAL OBSERVADO NESTE AMBIENTE (SQL Server 2022):
--    `sa` e membro do server role `sysadmin`, e sysadmin TEM unmask
--    IMPLICITO — ve o dado real sem nenhum GRANT. (A ideia comum de que
--    "sysadmin nao e isento de DDM" vale pra db_owner em alguns
--    cenarios, NAO pra sysadmin.) Alem disso, `GRANT UNMASK ... TO [sa]`
--    falha com Msg 15151: `sa` e login de servidor, mapeia pra `dbo`
--    dentro do banco, nao existe como principal chamado "sa".
--    => Nada a fazer aqui: a extracao da Fase 1 continua trazendo dado
--       real porque roda como sysadmin. Validado em Parte 3 do relatorio.
--
--    Em producao, o login de extracao NAO seria sysadmin — seria um
--    principal dedicado com `GRANT UNMASK ON Person.EmailAddress
--    (EmailAddress) TO [svc_extracao_bronze]` (granular, so nas colunas
--    que ele precisa ler sem mascara).

-- 3. Cria um login "analista" SEM unmask — demo local, senha soh pra
--    ambiente local, nunca usar um padrao desses fora do Docker local.
DROP USER IF EXISTS [governanca_analista];
DROP LOGIN IF EXISTS [governanca_analista];
GO
CREATE LOGIN [governanca_analista] WITH PASSWORD = 'Analista#2026Local!';
GO
CREATE USER [governanca_analista] FOR LOGIN [governanca_analista];
GO
GRANT SELECT ON Person.Person TO [governanca_analista];
GRANT SELECT ON Person.EmailAddress TO [governanca_analista];
-- (de proposito: nenhum GRANT UNMASK aqui — este login deve ver mascarado)
GO

-- 4. Validacao — rode os dois blocos abaixo e compare o resultado.

-- Como `sa` (ve o dado REAL — sysadmin tem unmask implicito):
SELECT TOP 5 BusinessEntityID, FirstName, LastName
FROM Person.Person
ORDER BY BusinessEntityID;

SELECT TOP 5 BusinessEntityID, EmailAddress
FROM Person.EmailAddress
ORDER BY BusinessEntityID;

-- Como `governanca_analista` (deve ver MASCARADO — conecte com esse
-- login, ex: sqlcmd -S localhost -U governanca_analista -P 'Analista#2026Local!'
-- -d AdventureWorks2022, e rode as duas queries acima de novo):
--   FirstName/LastName viram algo como "K***"
--   EmailAddress vira algo como "kXXX@XXXX.com"
