-- Reverte o que fase7_data_masking.sql fez. Nao destroi dado (mascara
-- e so metadado), so remove as regras e os principais criados.

USE AdventureWorks2022;
GO

DROP USER IF EXISTS [governanca_analista];
GO
DROP LOGIN IF EXISTS [governanca_analista];
GO

ALTER TABLE Person.EmailAddress ALTER COLUMN EmailAddress DROP MASKED;
GO
ALTER TABLE Person.Person ALTER COLUMN FirstName DROP MASKED;
GO
ALTER TABLE Person.Person ALTER COLUMN LastName DROP MASKED;
GO
