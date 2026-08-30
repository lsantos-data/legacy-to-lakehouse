-- Staging: vendedores do AdventureWorks (Sales.SalesPerson).
-- Tabela NOVA na extracao (fase 10) — antes so tinhamos SalesPersonID
-- solto em SalesOrderHeader, sem dimensao.
--
-- Nomes de coluna confirmados contra sys.columns de Sales.SalesPerson:
-- BusinessEntityID int, TerritoryID int NULL, SalesQuota money NULL,
-- Bonus/SalesYTD/SalesLastYear money, CommissionPct smallmoney,
-- rowguid, ModifiedDate datetime. 17 linhas.

with source as (
    select * from {{ source('bronze_sqlserver', 'sales_salesperson') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (
        partition by BusinessEntityID
        order by dt desc, ModifiedDate desc
    ) = 1
),

renamed as (
    select
        BusinessEntityID                       as business_entity_id,
        TerritoryID                            as territory_id,
        cast(SalesQuota as decimal(19, 4))     as sales_quota,
        cast(Bonus as decimal(19, 4))          as bonus,
        cast(CommissionPct as decimal(10, 6))  as commission_pct,
        cast(SalesYTD as decimal(19, 4))       as sales_ytd,
        cast(SalesLastYear as decimal(19, 4))  as sales_last_year,
        cast(rowguid as varchar)               as row_guid,
        cast(ModifiedDate as timestamp)        as modified_date
    from deduped
)

select * from renamed
