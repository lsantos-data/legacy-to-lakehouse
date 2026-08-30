-- Grain: 1 linha por item de pedido.
with order_items as (
    select * from {{ ref('stg_mysql__order_items') }}
),
orders as (
    select * from {{ ref('stg_mysql__orders') }}
)

select
    oi.order_id,
    oi.order_item_id,
    -- AJUSTADO (agente): no staging a coluna se chama `order_purchased_at`.
    -- Mantenho o nome de saída `order_purchase_timestamp` que os models a
    -- jusante (mart_revenue_usd_comparison) esperam.
    orders.order_purchased_at as order_purchase_timestamp,
    orders.customer_id,
    orders.order_status,
    oi.product_id,
    oi.seller_id,
    oi.price,
    oi.freight_value
from order_items oi
inner join orders on orders.order_id = oi.order_id
