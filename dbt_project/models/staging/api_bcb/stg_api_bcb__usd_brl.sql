-- AJUSTADO (agente): o Bronze de api_bcb NÃO guarda `data` como texto
-- dd/mm/yyyy nem `valor` como texto. O extrator (ingestion/extract_bcb_api_
-- to_bronze.py) já converte: `data` -> TIMESTAMP, `valor` -> DOUBLE.
-- Então aqui é `cast(data as date)`, sem strptime. Dedup pela partição dt
-- mais recente, igual aos outros staging (BCB é incremental, partições dt
-- se sobrepõem em `data`).

with source as (
    select * from {{ source('bronze_api_bcb', 'usd_brl') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (partition by data order by dt desc) = 1
),

renamed as (
    select
        cast(data as date)                as rate_date,
        try_cast(valor as decimal(10, 4)) as usd_brl_rate
    from deduped
)

select * from renamed
