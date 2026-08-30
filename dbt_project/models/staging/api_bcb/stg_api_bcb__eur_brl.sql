-- Mesma lógica de stg_api_bcb__usd_brl.sql (ver nota lá): `data` já é
-- TIMESTAMP e `valor` DOUBLE no Bronze; dedup pela partição dt mais recente.

with source as (
    select * from {{ source('bronze_api_bcb', 'eur_brl') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (partition by data order by dt desc) = 1
),

renamed as (
    select
        cast(data as date)                as rate_date,
        try_cast(valor as decimal(10, 4)) as eur_brl_rate
    from deduped
)

select * from renamed
