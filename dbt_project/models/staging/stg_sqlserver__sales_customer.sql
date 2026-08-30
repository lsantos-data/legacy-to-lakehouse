with source as (
    select * from {{ source('bronze_sqlserver', 'sales_customer') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (
        partition by CustomerID
        order by dt desc, ModifiedDate desc
    ) = 1
),

renamed as (
    select
        CustomerID                       as customer_id,
        cast(PersonID as bigint)         as person_id,
        cast(StoreID as bigint)          as store_id,
        TerritoryID                      as territory_id,
        AccountNumber                    as account_number,
        cast(rowguid as varchar)         as row_guid,
        cast(ModifiedDate as timestamp)  as modified_date
    from deduped
)

select * from renamed
