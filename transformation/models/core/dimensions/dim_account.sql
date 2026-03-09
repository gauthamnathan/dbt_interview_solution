{{
    config(
        materialized='table',
        tags=['dimension', 'customer']
    )
}}

with accounts as (
    select * from {{ ref('stg_salesforce__account') }}
    where not isdeleted
),

parent_accounts as (
    select
        account_id,
        name as parent_name,
        type as parent_type
    from accounts
),

enriched_accounts as (
    select        
        {{ dbt_utils.generate_surrogate_key(['a.account_id']) }} as account_key, -- Surrogate key 
        a.account_id, -- Natural key        
        -- Attributes
        a.name as account_name,
        a.type as account_type,
        a.industry,
        a.annualrevenue as annual_revenue,
        a.numberofemployees as number_of_employees,
        a.ownership,
        a.rating,        
        -- Geographic attributes
        a.billingcity as billing_city,
        a.billingstate as billing_state,
        a.billingcountry as billing_country,        
        -- Parent hierarchy
        a.parentid as parent_account_id,
        p.parent_name,
        p.parent_type,        
        -- Classification
        case
            when a.annualrevenue >= 1000000 then 'Enterprise'
            when a.annualrevenue >= 100000 then 'Mid-Market'
            when a.annualrevenue > 0 then 'SMB'
            else 'Unknown'
        end as account_segment,        
        -- Metadata
        a.createddate as created_date,
        a.lastmodifieddate as last_modified_date        
    from accounts a
    left join parent_accounts p
        on a.parentid = p.account_id
)

select * from enriched_accounts
