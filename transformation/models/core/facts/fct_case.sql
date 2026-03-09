{{
    config(
        materialized='table',
        tags=['fact', 'support']
    )
}}

with cases as (
    select * from {{ ref('int_cases_with_duration') }}
),

dim_account as (
    select account_key, account_id from {{ ref('dim_account') }}
),

dim_user as (
    select user_key, user_id from {{ ref('dim_user') }}
),

final as (
    select        
        {{ dbt_utils.generate_surrogate_key(['c.case_id']) }} as case_key, -- Surrogate key        
        -- Foreign keys
        coalesce(a.account_key, '-1') as account_key,
        coalesce(u.user_key, '-1') as owner_key,        
        -- Date keys
        cast(c.createddate as date) as created_date,
        cast(c.closeddate as date) as closed_date,        
        -- Degenerate dimensions
        c.case_id,
        c.casenumber as case_number,
        c.subject,
        c.status,
        c.priority,
        c.type as case_type,
        c.reason,
        c.origin,        
        -- Measures
        c.hours_to_resolution,
        c.business_hours_to_resolution,
        c.hours_to_first_response,        
        -- Flags
        c.isclosed as is_closed,
        c.isescalated as is_escalated,
        c.sla_status,        
        case
            when c.priority = 'High' then 1
            when c.priority = 'Medium' then 2
            when c.priority = 'Low' then 3
            else 4
        end as priority_rank        
    from cases c
    left join dim_account a
        on c.accountid = a.account_id
    left join dim_user u
        on c.ownerid = u.user_id
)

select * from final
