with source as (
    select * from {{ source('bronze_sqlserver', 'sales_salesorderdetail') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (
        partition by SalesOrderDetailID
        order by dt desc, ModifiedDate desc
    ) = 1
),

renamed as (
    select
        SalesOrderID                            as sales_order_id,
        SalesOrderDetailID                      as sales_order_detail_id,
        CarrierTrackingNumber                   as carrier_tracking_number,
        OrderQty                                as order_qty,
        ProductID                               as product_id,
        SpecialOfferID                          as special_offer_id,
        cast(UnitPrice as decimal(19, 4))       as unit_price,
        cast(UnitPriceDiscount as decimal(19, 4)) as unit_price_discount,
        cast(LineTotal as decimal(38, 6))       as line_total,
        cast(rowguid as varchar)                as row_guid,
        cast(ModifiedDate as timestamp)         as modified_date
    from deduped
)

select * from renamed
