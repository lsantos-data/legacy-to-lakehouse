-- Olist: IDs são hash (varchar), não converter para int.
-- CEP prefix é código de 5 dígitos com zero à esquerda significativo -> varchar.

with source as (
    select * from {{ source('bronze_mysql', 'customers') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (partition by customer_id order by dt desc) = 1
),

renamed as (
    select
        customer_id                                             as customer_id,
        customer_unique_id                                      as customer_unique_id,
        lpad(cast(customer_zip_code_prefix as varchar), 5, '0') as customer_zip_code_prefix,
        customer_city                                           as customer_city,
        customer_state                                          as customer_state
    from deduped
)

select * from renamed
