{{
    config(
        materialized='table',
        tags=['dimension', 'product']
    )
}}

with products as (
    select * from {{ ref('stg_salesforce__product_2') }}
),

pricebook_entries as (
    -- Take the single most recent active pricebook entry per product to avoid fan-out
    select * from (
        select
            *,
            row_number() over (
                partition by product2id
                order by pricebook_entry_id
            ) as rn
        from {{ ref('stg_salesforce__pricebook_entry') }}
        where isactive = true
    ) where rn = 1
),

product_pricing as (
    select
        
        {{ dbt_utils.generate_surrogate_key(['p.product_id']) }} as product_key, -- Surrogate key
        p.product_id, -- Natural key        
        -- Attributes
        p.name as product_name,
        p.productcode as product_code,
        p.family as product_family,
        p.description,
        p.isactive as is_active,        
        -- Pricing (from current pricebook)
        pe.unitprice as unit_price,
        pe.isactive as price_is_active,        
        -- Metadata
        p.createddate as created_date,
        p.lastmodifieddate as last_modified_date        
    from products p
    left join pricebook_entries pe
        on p.product_id = pe.product2id
)

select * from product_pricing
