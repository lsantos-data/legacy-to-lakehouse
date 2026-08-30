-- Grain: 1 linha por cliente pessoa-fisica (Sales.Customer.PersonID
-- preenchido — exclui clientes que sao lojas/B2B, fora do nosso escopo).
with customers as (
    select * from {{ ref('stg_sqlserver__sales_customer') }}
    where person_id is not null
),
people as (
    select * from {{ ref('stg_sqlserver__person_person') }}
),
emails as (
    select * from {{ ref('stg_sqlserver__person_emailaddress') }}
),
demographics as (
    select * from {{ ref('int_sqlserver__person_demographics') }}
)

select
    c.customer_id,
    p.business_entity_id as person_id,
    -- Mascarado por padrao (ver macros/pii_masking.sql — a mascara do
    -- SQL Server nao chega ate aqui, entao reaplicamos na Gold).
    {{ mask_name('p.first_name') }} as first_name,
    {{ mask_name('p.last_name') }} as last_name,
    {{ mask_email('e.email_address') }} as email_address,
    d.marital_status,
    d.yearly_income,
    d.education,
    d.occupation,
    -- AJUSTADO (agente): a coluna no int_ model chama `home_owner_flag`
    d.home_owner_flag as is_home_owner,
    d.number_cars_owned,
    coalesce(d.is_survey_stub, true) as is_survey_stub
from customers c
inner join people p on p.business_entity_id = c.person_id
left join emails e on e.business_entity_id = p.business_entity_id
left join demographics d on d.business_entity_id = p.business_entity_id
