select
    product_id,
    -- AJUSTADO (agente): no staging a coluna já se chama `product_name`
    product_name,
    product_number,
    color,
    list_price,
    standard_cost,
    product_line,
    class,
    style
from {{ ref('stg_sqlserver__production_product') }}
