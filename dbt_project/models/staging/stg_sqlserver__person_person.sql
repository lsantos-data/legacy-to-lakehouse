with source as (
    select * from {{ source('bronze_sqlserver', 'person_person') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (
        partition by BusinessEntityID
        order by dt desc, ModifiedDate desc
    ) = 1
),

renamed as (
    select
        BusinessEntityID                     as business_entity_id,
        PersonType                           as person_type,
        NameStyle                            as name_style,
        Title                                as title,
        FirstName                            as first_name,
        MiddleName                           as middle_name,
        LastName                             as last_name,
        Suffix                               as suffix,
        EmailPromotion                       as email_promotion,
        cast(AdditionalContactInfo as varchar) as additional_contact_info,
        cast(Demographics as varchar)        as demographics,
        cast(rowguid as varchar)             as row_guid,
        cast(ModifiedDate as timestamp)      as modified_date
    from deduped
)

select * from renamed
