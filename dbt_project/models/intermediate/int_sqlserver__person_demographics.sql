-- Migração da view legada [Sales].[vPersonDemographics] (AdventureWorks2022).
--
-- Original: CROSS APPLY Demographics.nodes('/IndividualSurvey') + 12x .value()
-- com XQuery/namespace, e CONVERT(datetime, REPLACE(x,'Z',''), 101) pras datas.
-- DuckDB não tem XQuery estilo T-SQL; aqui o shred é por regexp_extract sobre
-- o XML como texto (o payload é sempre 1 linha, elementos sem atributos).
--
-- Comportamento preservado da view: 1 linha por pessoa com Demographics não
-- nulo. No AdventureWorks isso são as 19.972 linhas de Person.Person (todas
-- têm ao menos <TotalPurchaseYTD>); ~18.484 têm o survey completo, o resto
-- fica com os demais campos nulos — igual à view original.

with person as (

    select
        business_entity_id,
        demographics
    from {{ ref('stg_sqlserver__person_person') }}
    where demographics is not null

),

extracted as (

    select
        business_entity_id,
        nullif(regexp_extract(demographics, '<TotalPurchaseYTD>([^<]*)</TotalPurchaseYTD>', 1), '')     as total_purchase_ytd_raw,
        nullif(regexp_extract(demographics, '<DateFirstPurchase>([^<]*)</DateFirstPurchase>', 1), '')   as date_first_purchase_raw,
        nullif(regexp_extract(demographics, '<BirthDate>([^<]*)</BirthDate>', 1), '')                   as birth_date_raw,
        nullif(regexp_extract(demographics, '<MaritalStatus>([^<]*)</MaritalStatus>', 1), '')           as marital_status_raw,
        nullif(regexp_extract(demographics, '<YearlyIncome>([^<]*)</YearlyIncome>', 1), '')             as yearly_income_raw,
        nullif(regexp_extract(demographics, '<Gender>([^<]*)</Gender>', 1), '')                         as gender_raw,
        nullif(regexp_extract(demographics, '<TotalChildren>([^<]*)</TotalChildren>', 1), '')           as total_children_raw,
        nullif(regexp_extract(demographics, '<NumberChildrenAtHome>([^<]*)</NumberChildrenAtHome>', 1), '') as number_children_at_home_raw,
        nullif(regexp_extract(demographics, '<Education>([^<]*)</Education>', 1), '')                    as education_raw,
        nullif(regexp_extract(demographics, '<Occupation>([^<]*)</Occupation>', 1), '')                 as occupation_raw,
        nullif(regexp_extract(demographics, '<HomeOwnerFlag>([^<]*)</HomeOwnerFlag>', 1), '')           as home_owner_flag_raw,
        nullif(regexp_extract(demographics, '<NumberCarsOwned>([^<]*)</NumberCarsOwned>', 1), '')       as number_cars_owned_raw
    from person

),

typed as (

    select
        business_entity_id,
        cast(total_purchase_ytd_raw as decimal(19, 4))                     as total_purchase_ytd,
        -- o valor no XML vem como '2003-09-01Z'; a view original tira o 'Z'
        try_cast(replace(date_first_purchase_raw, 'Z', '') as date)        as date_first_purchase,
        try_cast(replace(birth_date_raw, 'Z', '') as date)                 as birth_date,
        marital_status_raw                                                 as marital_status,
        yearly_income_raw                                                  as yearly_income,
        gender_raw                                                         as gender,
        cast(total_children_raw as integer)                                as total_children,
        cast(number_children_at_home_raw as integer)                       as number_children_at_home,
        trim(education_raw)                                                as education,
        trim(occupation_raw)                                               as occupation,
        home_owner_flag_raw = '1'                                          as home_owner_flag,
        cast(number_cars_owned_raw as integer)                             as number_cars_owned,
        -- não filtra nada; marca as ~1.488 linhas que só têm <TotalPurchaseYTD>
        -- (sem survey), pra consumidores fazerem `where not is_survey_stub`
        birth_date_raw is null                                             as is_survey_stub
    from extracted

)

select * from typed
