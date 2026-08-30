-- Silver / staging: 1 linha por pedido (SalesOrderID), última versão.
-- O Bronze acumula várias fotos por dt=; aqui deduplicamos pela partição
-- mais recente + ModifiedDate. Só renomeia (snake_case) e tipa — sem regra
-- de negócio.

with source as (
    select * from {{ source('bronze_sqlserver', 'sales_salesorderheader') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (
        partition by SalesOrderID
        order by dt desc, ModifiedDate desc
    ) = 1
),

renamed as (
    select
        SalesOrderID                        as sales_order_id,
        cast(RevisionNumber as integer)     as revision_number,
        cast(OrderDate as timestamp)        as order_date,
        cast(DueDate as timestamp)          as due_date,
        cast(ShipDate as timestamp)         as ship_date,
        cast("Status" as integer)           as status_code,
        OnlineOrderFlag                     as is_online_order,
        SalesOrderNumber                    as sales_order_number,
        PurchaseOrderNumber                 as purchase_order_number,
        AccountNumber                       as account_number,
        CustomerID                          as customer_id,
        cast(SalesPersonID as bigint)       as sales_person_id,
        TerritoryID                         as territory_id,
        BillToAddressID                     as bill_to_address_id,
        ShipToAddressID                     as ship_to_address_id,
        ShipMethodID                        as ship_method_id,
        cast(CreditCardID as bigint)        as credit_card_id,
        CreditCardApprovalCode              as credit_card_approval_code,
        cast(CurrencyRateID as bigint)      as currency_rate_id,
        cast(SubTotal as decimal(19, 4))    as subtotal_amount,
        cast(TaxAmt as decimal(19, 4))      as tax_amount,
        cast(Freight as decimal(19, 4))     as freight_amount,
        cast(TotalDue as decimal(19, 4))    as total_due_amount,
        cast("Comment" as varchar)          as comment,
        cast(rowguid as varchar)            as row_guid,
        cast(ModifiedDate as timestamp)     as modified_date
    from deduped
)

select * from renamed
