-- No Olist um review_id pode aparecer ligado a mais de um order_id;
-- a chave real do staging é (review_id, order_id).

with source as (
    select * from {{ source('bronze_mysql', 'order_reviews') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (
        partition by review_id, order_id
        order by dt desc
    ) = 1
),

renamed as (
    select
        review_id                                                    as review_id,
        order_id                                                     as order_id,
        review_score                                                 as review_score,
        review_comment_title                                         as review_comment_title,
        review_comment_message                                       as review_comment_message,
        try_cast(nullif(trim(review_creation_date), '') as timestamp)   as review_created_at,
        try_cast(nullif(trim(review_answer_timestamp), '') as timestamp) as review_answered_at
    from deduped
)

select * from renamed
