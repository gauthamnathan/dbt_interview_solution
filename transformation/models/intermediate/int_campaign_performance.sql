{{
    config(
        materialized='table',
        tags=['intermediate', 'marketing']
    )
}}

with campaigns as (
    select * from {{ ref('stg_salesforce__campaign') }}
    where not isdeleted
),

leads as (
    select * from {{ ref('stg_salesforce__lead') }}
    where not isdeleted
),

opportunities as (
    select * from {{ ref('stg_salesforce__opportunity') }}
    where not isdeleted
),

-- Aggregate leads by campaign
-- Note: leads do not carry a campaignid in this dataset; stub returns empty
campaign_leads as (
    select
        cast(null as varchar) as campaignid,
        cast(0 as bigint) as leads_generated,
        cast(0 as bigint) as leads_converted,
        cast(0 as bigint) as leads_qualified
    where 1 = 0
),

-- Aggregate opportunities by campaign
campaign_opportunities as (
    select
        campaignid,
        count(*) as opportunities_created,
        count(case when iswon then 1 end) as opportunities_won,
        count(case when isclosed and not iswon then 1 end) as opportunities_lost,
        sum(case when iswon then amount else 0 end) as revenue_won,
        sum(case when not isclosed then amount else 0 end) as pipeline_value,
        avg(case when iswon then amount end) as avg_deal_size
    from opportunities
    where campaignid is not null
    group by campaignid
),

-- Combine campaign metrics
campaign_metrics as (
    select
        c.campaign_id,
        c.name as campaign_name,
        c.type as campaign_type,
        c.status as campaign_status,
        c.startdate as campaign_start_date,
        c.enddate as campaign_end_date,
        
        -- Campaign investment
        coalesce(c.actualcost, 0) as actual_cost,
        coalesce(c.budgetedcost, 0) as budgeted_cost,
        coalesce(c.expectedrevenue, 0) as expected_revenue,
        
        -- Lead metrics
        coalesce(l.leads_generated, 0) as leads_generated,
        coalesce(l.leads_converted, 0) as leads_converted,
        coalesce(l.leads_qualified, 0) as leads_qualified,
        
        -- Opportunity metrics
        coalesce(o.opportunities_created, 0) as opportunities_created,
        coalesce(o.opportunities_won, 0) as opportunities_won,
        coalesce(o.opportunities_lost, 0) as opportunities_lost,
        
        -- Revenue metrics
        coalesce(o.revenue_won, 0) as revenue_won,
        coalesce(o.pipeline_value, 0) as pipeline_value,
        coalesce(o.avg_deal_size, 0) as avg_deal_size,
        
        c.createddate,
        c.systemmodstamp
        
    from campaigns c
    left join campaign_leads l on c.campaign_id = l.campaignid
    left join campaign_opportunities o on c.campaign_id = o.campaignid
),

calculated_metrics as (
    select
        *,
        
        -- Conversion rates
        case 
            when leads_generated > 0 
            then cast(leads_converted as decimal(10,4)) / leads_generated 
            else 0 
        end as lead_conversion_rate,
        
        case 
            when opportunities_created > 0 
            then cast(opportunities_won as decimal(10,4)) / opportunities_created 
            else 0 
        end as opportunity_win_rate,
        
        -- ROI metrics
        case 
            when actual_cost > 0 
            then (revenue_won - actual_cost) / actual_cost 
            else 0 
        end as roi,
        
        case 
            when leads_generated > 0 
            then actual_cost / leads_generated 
            else 0 
        end as cost_per_lead,
        
        case 
            when opportunities_created > 0 
            then actual_cost / opportunities_created 
            else 0 
        end as cost_per_opportunity,
        
        -- Campaign duration
        {{ dbt.datediff('campaign_start_date', 'coalesce(campaign_end_date, current_date)', 'day') }} as campaign_duration_days,
        
        -- Status flags
        case when campaign_end_date < current_date then true else false end as is_completed
        
    from campaign_metrics
)

select * from calculated_metrics
