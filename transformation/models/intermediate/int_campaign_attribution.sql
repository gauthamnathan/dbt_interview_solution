{{
    config(
        materialized='table',
        tags=['intermediate', 'marketing', 'attribution']
    )
}}

with campaigns as (
    select * from {{ ref('stg_salesforce__campaign') }}
    where not isdeleted
),

opportunities as (
    select * from {{ ref('stg_salesforce__opportunity') }}
    where not isdeleted
),

leads as (
    select * from {{ ref('stg_salesforce__lead') }}
    where not isdeleted
),

-- Aggregate leads by campaign
-- Note: leads do not carry a campaignid in this dataset; stub returns empty
campaign_leads as (
    select
        cast(null as varchar) as campaignid,
        cast(0 as bigint) as total_leads,
        cast(0 as bigint) as converted_leads,
        cast(0 as bigint) as active_leads,
        cast(0 as bigint) as dead_leads,
        cast(null as timestamp) as first_lead_date,
        cast(null as timestamp) as last_lead_date
    where 1 = 0
),

-- Aggregate opportunities by campaign
campaign_opportunities as (
    select
        campaignid,
        count(*) as total_opportunities,
        count(case when iswon then 1 end) as won_opportunities,
        count(case when isclosed and not iswon then 1 end) as lost_opportunities,
        count(case when not isclosed then 1 end) as open_opportunities,
        
        -- Revenue metrics
        sum(case when iswon then amount else 0 end) as total_won_revenue,
        sum(case when not isclosed then amount else 0 end) as pipeline_value,
        sum(amount) as total_opportunity_value,
        
        avg(case when iswon then amount end) as avg_won_deal_size,
        
        -- Timing metrics
        min(createddate) as first_opportunity_date,
        max(createddate) as last_opportunity_date,
        avg(case when isclosed then datediff('day', createddate, closedate) end) as avg_sales_cycle_days
        
    from opportunities
    where campaignid is not null
    group by campaignid
),

-- Combine campaign data with attribution metrics
campaign_metrics as (
    select
        c.campaign_id,
        c.name as campaign_name,
        c.type as campaign_type,
        c.status as campaign_status,
        c.startdate as campaign_start_date,
        c.enddate as campaign_end_date,
        c.isactive as is_campaign_active,
        
        -- Cost metrics
        c.actualcost as actual_cost,
        c.budgetedcost as budgeted_cost,
        c.expectedrevenue as expected_revenue,
        c.expectedresponse as expected_response,
        
        -- Lead metrics
        coalesce(cl.total_leads, 0) as total_leads,
        coalesce(cl.converted_leads, 0) as converted_leads,
        coalesce(cl.active_leads, 0) as active_leads,
        coalesce(cl.dead_leads, 0) as dead_leads,
        cl.first_lead_date,
        cl.last_lead_date,
        
        -- Opportunity metrics
        coalesce(co.total_opportunities, 0) as total_opportunities,
        coalesce(co.won_opportunities, 0) as won_opportunities,
        coalesce(co.lost_opportunities, 0) as lost_opportunities,
        coalesce(co.open_opportunities, 0) as open_opportunities,
        
        -- Revenue metrics
        coalesce(co.total_won_revenue, 0) as total_won_revenue,
        coalesce(co.pipeline_value, 0) as pipeline_value,
        coalesce(co.total_opportunity_value, 0) as total_opportunity_value,
        coalesce(co.avg_won_deal_size, 0) as avg_won_deal_size,
        co.avg_sales_cycle_days,
        
        co.first_opportunity_date,
        co.last_opportunity_date,
        
        -- Salesforce standard metrics
        c.numberofleads as salesforce_num_leads,
        c.numberofconvertedleads as salesforce_num_converted_leads,
        c.numberofcontacts as salesforce_num_contacts,
        c.numberofopportunities as salesforce_num_opportunities,
        c.numbersent as num_sent,
        c.numberofresponses as num_responses
        
    from campaigns c
    left join campaign_leads cl
        on c.campaign_id = cl.campaignid
    left join campaign_opportunities co
        on c.campaign_id = co.campaignid
),

-- Calculate derived metrics and KPIs
final as (
    select
        *,
        
        -- Conversion rates
        case 
            when total_leads > 0 
            then round(100.0 * converted_leads / total_leads, 2) 
            else 0 
        end as lead_conversion_rate_pct,
        
        case 
            when total_opportunities > 0 
            then round(100.0 * won_opportunities / total_opportunities, 2) 
            else 0 
        end as opportunity_win_rate_pct,
        
        -- Cost per metrics
        case 
            when total_leads > 0 
            then round(actual_cost / total_leads, 2) 
            else 0 
        end as cost_per_lead,
        
        case 
            when converted_leads > 0 
            then round(actual_cost / converted_leads, 2) 
            else 0 
        end as cost_per_converted_lead,
        
        case 
            when won_opportunities > 0 
            then round(actual_cost / won_opportunities, 2) 
            else 0 
        end as cost_per_won_opportunity,
        
        -- ROI calculations
        case 
            when actual_cost > 0 
            then round(100.0 * (total_won_revenue - actual_cost) / actual_cost, 2) 
            else 0 
        end as roi_percentage,
        
        case 
            when actual_cost > 0 
            then round(total_won_revenue / actual_cost, 2) 
            else 0 
        end as revenue_multiple,
        
        -- Attribution metrics
        total_won_revenue - actual_cost as net_revenue,
        
        -- Response rate
        case 
            when num_sent > 0 
            then round(100.0 * num_responses / num_sent, 2) 
            else 0 
        end as response_rate_pct,
        
        -- Campaign duration
        datediff('day', campaign_start_date, coalesce(campaign_end_date, current_date)) as campaign_duration_days,
        
        -- Performance indicators
        case
            when total_won_revenue > actual_cost * 3 then 'High Performer'
            when total_won_revenue > actual_cost then 'Profitable'
            when total_won_revenue > 0 then 'Break Even'
            else 'Underperforming'
        end as campaign_performance_tier
        
    from campaign_metrics
)

select * from final
