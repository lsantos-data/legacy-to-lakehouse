with products as (
    select * from {{ ref('stg_mysql__products') }}
),
translation as (
    select * from {{ ref('stg_mysql__product_category_translation') }}
)

select
    p.product_id,
    p.product_category_name,
    t.product_category_name_english,
    p.product_weight_g,
    p.product_length_cm,
    p.product_height_cm,
    p.product_width_cm
from products p
left join translation t on t.product_category_name = p.product_category_name
