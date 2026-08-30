-- "lenght" é erro de digitação do próprio dataset Olist; corrigido para
-- "length" aqui no staging.

with source as (
    select * from {{ source('bronze_mysql', 'products') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (partition by product_id order by dt desc) = 1
),

renamed as (
    select
        product_id                                as product_id,
        product_category_name                     as product_category_name,
        cast(product_name_lenght as bigint)       as product_name_length,
        cast(product_description_lenght as bigint) as product_description_length,
        cast(product_photos_qty as bigint)        as product_photos_qty,
        cast(product_weight_g as bigint)          as product_weight_g,
        cast(product_length_cm as bigint)         as product_length_cm,
        cast(product_height_cm as bigint)         as product_height_cm,
        cast(product_width_cm as bigint)          as product_width_cm
    from deduped
)

select * from renamed
