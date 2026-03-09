{{
    config(
        materialized='table',
        tags=['intermediate', 'support']
    )
}}

with cases as (
    select * from {{ ref('stg_salesforce__case') }}
    where not isdeleted
),

cases_with_metrics as (
    select
        c.*,
        
        -- Resolution time
        datediff('hour', c.createddate, coalesce(c.closeddate, current_timestamp)) as hours_to_resolution,
        
        -- Business hours calculation (8 hours/day, 5 days/week)
        datediff('hour', c.createddate, coalesce(c.closeddate, current_timestamp)) * 0.625 as business_hours_to_resolution,
        
        -- SLA status categorization
        case
            when c.priority = 'High' and datediff('hour', c.createddate, coalesce(c.closeddate, current_timestamp)) <= 24 then 'Met SLA'
            when c.priority = 'High' and datediff('hour', c.createddate, coalesce(c.closeddate, current_timestamp)) > 24 then 'Missed SLA'
            when c.priority = 'Medium' and datediff('hour', c.createddate, coalesce(c.closeddate, current_timestamp)) <= 72 then 'Met SLA'
            when c.priority = 'Medium' and datediff('hour', c.createddate, coalesce(c.closeddate, current_timestamp)) > 72 then 'Missed SLA'
            when datediff('hour', c.createddate, coalesce(c.closeddate, current_timestamp)) <= 168 then 'Met SLA'
            else 'Missed SLA'
        end as sla_status,
        
        -- First response time
        datediff('hour', c.createddate, c.lastmodifieddate) as hours_to_first_response
        
    from cases c
)

select * from cases_with_metrics
