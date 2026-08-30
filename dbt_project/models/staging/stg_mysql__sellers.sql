with source as (
    select * from {{ source('bronze_mysql', 'sellers') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (partition by seller_id order by dt desc) = 1
),

renamed as (
    select
        seller_id                                             as seller_id,
        lpad(cast(seller_zip_code_prefix as varchar), 5, '0') as seller_zip_code_prefix,
        seller_city                                           as seller_city,
        seller_state                                          as seller_state
    from deduped
)

select * from renamed
