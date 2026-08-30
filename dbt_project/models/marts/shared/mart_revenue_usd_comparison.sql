-- Compara faturamento mensal dos dois negocios em USD:
-- AdventureWorks ja fatura em USD; Olist fatura em BRL e e convertido
-- usando a cotacao media do BCB no mes.
with sqlserver_monthly as (
    select
        date_trunc('month', order_date) as month,
        sum(line_total) as revenue_usd
    from {{ ref('fct_sales_order_items_sqlserver') }}
    group by 1
),

olist_monthly as (
    select
        date_trunc('month', order_purchase_timestamp) as month,
        sum(price + freight_value) as revenue_brl
    from {{ ref('fct_order_items_olist') }}
    group by 1
),

rates_monthly as (
    select
        date_trunc('month', rate_date) as month,
        avg(usd_brl_rate) as avg_usd_brl_rate
    from {{ ref('mart_exchange_rates_daily') }}
    group by 1
)

select
    coalesce(s.month, o.month)          as month,
    s.revenue_usd                        as adventureworks_revenue_usd,
    o.revenue_brl                        as olist_revenue_brl,
    r.avg_usd_brl_rate,
    round({{ safe_divide('o.revenue_brl', 'r.avg_usd_brl_rate') }}, 2) as olist_revenue_usd
from sqlserver_monthly s
full outer join olist_monthly o on o.month = s.month
left join rates_monthly r on r.month = coalesce(s.month, o.month)
order by 1
