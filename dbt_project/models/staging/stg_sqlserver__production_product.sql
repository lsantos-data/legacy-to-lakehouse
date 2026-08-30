with source as (
    select * from {{ source('bronze_sqlserver', 'production_product') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (
        partition by ProductID
        order by dt desc, ModifiedDate desc
    ) = 1
),

renamed as (
    select
        ProductID                              as product_id,
        "Name"                                 as product_name,
        ProductNumber                          as product_number,
        MakeFlag                               as is_make,
        FinishedGoodsFlag                      as is_finished_goods,
        Color                                  as color,
        SafetyStockLevel                       as safety_stock_level,
        ReorderPoint                           as reorder_point,
        cast(StandardCost as decimal(19, 4))   as standard_cost,
        cast(ListPrice as decimal(19, 4))      as list_price,
        "Size"                                 as size,
        SizeUnitMeasureCode                    as size_unit_measure_code,
        WeightUnitMeasureCode                  as weight_unit_measure_code,
        cast(Weight as decimal(8, 2))          as weight,
        DaysToManufacture                      as days_to_manufacture,
        ProductLine                            as product_line,
        "Class"                                as class,
        "Style"                                as style,
        cast(ProductSubcategoryID as bigint)   as product_subcategory_id,
        cast(ProductModelID as bigint)         as product_model_id,
        cast(SellStartDate as timestamp)       as sell_start_date,
        cast(SellEndDate as timestamp)         as sell_end_date,
        try_cast(DiscontinuedDate as timestamp) as discontinued_date,
        cast(rowguid as varchar)               as row_guid,
        cast(ModifiedDate as timestamp)        as modified_date
    from deduped
)

select * from renamed
