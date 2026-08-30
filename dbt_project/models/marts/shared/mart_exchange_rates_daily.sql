with usd as (
    select * from {{ ref('stg_api_bcb__usd_brl') }}
),
eur as (
    select * from {{ ref('stg_api_bcb__eur_brl') }}
)

select
    coalesce(usd.rate_date, eur.rate_date) as rate_date,
    usd.usd_brl_rate,
    eur.eur_brl_rate
from usd
full outer join eur on eur.rate_date = usd.rate_date
