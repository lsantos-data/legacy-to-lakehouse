-- Teste customizado: valida que line_total do AdventureWorks bate com
-- o calculo esperado (qtd * preco unitario * (1 - desconto)), nao so
-- que a coluna existe/nao e nula. dbt test: PASSA se a query retornar
-- zero linhas (nenhuma violacao); FALHA se retornar alguma.
select
    sales_order_detail_id,
    line_total,
    order_qty,
    unit_price,
    unit_price_discount,
    round(order_qty * unit_price * (1 - unit_price_discount), 2) as line_total_calculado
from {{ ref('fct_sales_order_items_sqlserver') }}
where abs(line_total - round(order_qty * unit_price * (1 - unit_price_discount), 2)) > 0.01
