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

-- Remove pontos geocodificados fora do Brasil (erro conhecido do
-- dataset Olist — ~25-30 linhas de 738k, ex: CEP do RS geocodificado
-- nas Filipinas). Nao e interpretacao de negocio: sao coordenadas
-- fisicamente impossiveis pra um CEP brasileiro. Ausencia de dado
-- geografico pra esses poucos CEPs e melhor que dado errado.
select * from renamed
where geolocation_lat between -35 and 6
  and geolocation_lng between -75 and -30
