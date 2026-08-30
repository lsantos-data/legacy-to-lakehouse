with source as (
    select * from {{ source('bronze_mysql', 'orders') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (partition by order_id order by dt desc) = 1
),

renamed as (
    select
        order_id                                                        as order_id,
        customer_id                                                     as customer_id,
        order_status                                                    as order_status,
        try_cast(nullif(trim(order_purchase_timestamp), '') as timestamp)      as order_purchased_at,
        try_cast(nullif(trim(order_approved_at), '') as timestamp)            as order_approved_at,
        try_cast(nullif(trim(order_delivered_carrier_date), '') as timestamp)  as order_delivered_carrier_at,
        try_cast(nullif(trim(order_delivered_customer_date), '') as timestamp) as order_delivered_customer_at,
        try_cast(nullif(trim(order_estimated_delivery_date), '') as timestamp) as order_estimated_delivery_at
    from deduped
)

select * from renamed
