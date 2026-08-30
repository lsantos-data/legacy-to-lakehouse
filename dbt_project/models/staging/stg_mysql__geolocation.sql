-- geolocation não tem PK natural (vários pontos lat/lng por CEP prefix).
-- O dedupe aqui só remove as cópias idênticas entre snapshots dt=;
-- múltiplos pontos por CEP prefix são dado real e ficam.

with source as (
    select * from {{ source('bronze_mysql', 'geolocation') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (
        partition by
            geolocation_zip_code_prefix,
            geolocation_lat,
            geolocation_lng,
            geolocation_city,
            geolocation_state
        order by dt desc
    ) = 1
),

renamed as (
    select
        lpad(cast(geolocation_zip_code_prefix as varchar), 5, '0') as geolocation_zip_code_prefix,
        geolocation_lat                                            as geolocation_lat,
        geolocation_lng                                            as geolocation_lng,
        geolocation_city                                           as geolocation_city,
        geolocation_state                                          as geolocation_state
    from deduped
)

select * from renamed
