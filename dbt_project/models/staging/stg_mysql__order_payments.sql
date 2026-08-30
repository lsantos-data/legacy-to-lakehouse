with source as (
    select * from {{ source('bronze_mysql', 'order_payments') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (
        partition by order_id, payment_sequential
        order by dt desc
    ) = 1
),

renamed as (
    select
        order_id                                as order_id,
        payment_sequential                      as payment_sequential,
        payment_type                            as payment_type,
        payment_installments                    as payment_installments,
        cast(payment_value as decimal(10, 2))   as payment_value
    from deduped
)

select * from renamed
