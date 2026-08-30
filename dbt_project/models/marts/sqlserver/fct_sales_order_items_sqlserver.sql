-- Grain: 1 linha por item de pedido (Sales.SalesOrderDetail).
with order_items as (
    select * from {{ ref('stg_sqlserver__sales_salesorderdetail') }}
),
orders as (
    select * from {{ ref('stg_sqlserver__sales_salesorderheader') }}
)

select
    oi.sales_order_detail_id,
    oi.sales_order_id,
    o.order_date,
    o.customer_id,
    oi.product_id,
    oi.order_qty,
    oi.unit_price,
    oi.unit_price_discount,
    oi.line_total
from order_items oi
inner join orders o on o.sales_order_id = oi.sales_order_id
