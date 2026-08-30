with source as (
    select * from {{ source('bronze_mysql', 'product_category_translation') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (
        partition by product_category_name
        order by dt desc
    ) = 1
),

renamed as (
    select
        product_category_name         as product_category_name,
        product_category_name_english as product_category_name_english
    from deduped
)

select * from renamed
