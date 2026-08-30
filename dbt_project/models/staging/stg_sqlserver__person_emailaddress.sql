with source as (
    select * from {{ source('bronze_sqlserver', 'person_emailaddress') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (
        partition by EmailAddressID
        order by dt desc, ModifiedDate desc
    ) = 1
),

renamed as (
    select
        BusinessEntityID                as business_entity_id,
        EmailAddressID                  as email_address_id,
        EmailAddress                    as email_address,
        cast(rowguid as varchar)        as row_guid,
        cast(ModifiedDate as timestamp) as modified_date
    from deduped
)

select * from renamed
