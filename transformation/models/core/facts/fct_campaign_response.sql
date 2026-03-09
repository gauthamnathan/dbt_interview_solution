{{
    config(
        materialized='table',
        tags=['fact', 'marketing', 'attribution']
    )
}}

with campaign_attribution as (
    select * from {{ ref('int_campaign_attribution') }}
),

dim_campaign as (
    select campaign_key, campaign_id from {{ ref('dim_campaign') }}
),

final as (
    select
        -- Surrogate key
        {{ dbt_utils.generate_surrogate_key([
            'ca.campaign_id'
        ]) }} as campaign_response_key,
        
        -- Foreign keys
        coalesce(c.campaign_key, '-1') as campaign_key,
        
        -- Date keys
        cast(ca.campaign_start_date as date) as campaign_start_date,
        cast(ca.campaign_end_date as date) as campaign_end_date,
        cast(ca.first_lead_date as date) as first_lead_date,
        cast(ca.last_lead_date as date) as last_lead_date,
        cast(ca.first_opportunity_date as date) as first_opportunity_date,
        cast(ca.last_opportunity_date as date) as last_opportunity_date,
        
        -- Degenerate dimensions
        ca.campaign_id,
        ca.campaign_name,
        ca.campaign_type,
        ca.campaign_status,
        ca.is_campaign_active,
        ca.campaign_performance_tier,
        
        -- Cost measures
        coalesce(ca.actual_cost, 0) as actual_cost,
        coalesce(ca.budgeted_cost, 0) as budgeted_cost,
        coalesce(ca.expected_revenue, 0) as expected_revenue,
        ca.expected_response,
        
        -- Lead measures
        ca.total_leads,
        ca.converted_leads,
        ca.active_leads,
        ca.dead_leads,
        ca.salesforce_num_leads,
        ca.salesforce_num_converted_leads,
        
        -- Opportunity measures
        ca.total_opportunities,
        ca.won_opportunities,
        ca.lost_opportunities,
        ca.open_opportunities,
        ca.salesforce_num_opportunities,
        
        -- Revenue measures
        coalesce(ca.total_won_revenue, 0) as total_won_revenue,
        coalesce(ca.pipeline_value, 0) as pipeline_value,
        coalesce(ca.total_opportunity_value, 0) as total_opportunity_value,
        coalesce(ca.avg_won_deal_size, 0) as avg_won_deal_size,
        
        -- Response measures
        ca.num_sent,
        ca.num_responses,
        ca.salesforce_num_contacts,
        
        -- Calculated KPIs
        ca.lead_conversion_rate_pct,
        ca.opportunity_win_rate_pct,
        ca.response_rate_pct,
        
        -- Cost efficiency metrics
        coalesce(ca.cost_per_lead, 0) as cost_per_lead,
        coalesce(ca.cost_per_converted_lead, 0) as cost_per_converted_lead,
        coalesce(ca.cost_per_won_opportunity, 0) as cost_per_won_opportunity,
        
        -- ROI metrics
        ca.roi_percentage,
        ca.revenue_multiple,
        coalesce(ca.net_revenue, 0) as net_revenue,
        
        -- Time metrics
        ca.avg_sales_cycle_days,
        ca.campaign_duration_days,
        
        -- Derived flags
        case when ca.total_won_revenue > ca.actual_cost then 1 else 0 end as is_profitable,
        case when ca.roi_percentage > 100 then 1 else 0 end as is_high_roi,
        case when ca.lead_conversion_rate_pct > 10 then 1 else 0 end as is_high_converting
        
    from campaign_attribution ca
    left join dim_campaign c
        on ca.campaign_id = c.campaign_id
)

select * from final
