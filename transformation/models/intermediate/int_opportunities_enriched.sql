{{
    config(
        materialized='table',
        tags=['intermediate', 'sales']
    )
}}

with opportunities as (
    select * from {{ ref('stg_salesforce__opportunity') }}
    where not isdeleted
),

opportunities_with_metrics as (
    select
        o.*,
        
        -- Time-based calculations
        datediff('day', o.createddate, o.closedate) as days_to_close,
        datediff('day', o.createddate, current_date) as days_since_created,
        
        -- Stage analysis
        case
            when o.stagename in ('Prospecting', 'Qualification') then 'Early Stage'
            when o.stagename in ('Proposal', 'Negotiation') then 'Late Stage'
            when o.iswon then 'Won'
            when o.isclosed and not o.iswon then 'Lost'
            else 'Active'
        end as opportunity_status_group,
        
        -- Age buckets
        case
            when datediff('day', o.createddate, current_date) <= 30 then '0-30 days'
            when datediff('day', o.createddate, current_date) <= 60 then '31-60 days'
            when datediff('day', o.createddate, current_date) <= 90 then '61-90 days'
            else '90+ days'
        end as opportunity_age_bucket,
        
        -- Risk indicators
        case
            when not o.isclosed 
                and datediff('day', o.laststagechangedate::date, current_date) > 30
            then true
            else false
        end as is_stale,
        
        -- Window functions for ranking
        row_number() over (
            partition by o.accountid 
            order by o.createddate
        ) as account_opportunity_sequence,
        
        sum(o.amount) over (
            partition by o.ownerid, date_trunc('year', o.createddate)
        ) as owner_annual_pipeline
        
    from opportunities o
)

select * from opportunities_with_metrics
