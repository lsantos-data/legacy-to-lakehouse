with source as (
    select * from {{ source('bronze_mysql', 'order_items') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (
        partition by order_id, order_item_id
        order by dt desc
    ) = 1
),

renamed as (
    select
        order_id                                                as order_id,
        order_item_id                                           as order_item_id,
        product_id                                              as product_id,
        seller_id                                               as seller_id,
        try_cast(nullif(trim(shipping_limit_date), '') as timestamp) as shipping_limit_at,
        cast(price as decimal(10, 2))                           as price,
        cast(freight_value as decimal(10, 2))                   as freight_value
    from deduped
)

select * from renamed
