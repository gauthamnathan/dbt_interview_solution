{{
    config(
        materialized='table',
        tags=['aggregate', 'marketing']
    )
}}

with campaign_response as (
    select * from {{ ref('fct_campaign_response') }}
),

campaigns as (
    select 
        campaign_key,
        campaign_id,
        campaign_name,
        campaign_type
    from {{ ref('dim_campaign') }}
),

final as (
    select
        -- Surrogate key
        {{ dbt_utils.generate_surrogate_key(['cr.campaign_id']) }} as campaign_roi_key,
        
        -- Dimensions
        cr.campaign_key,
        cr.campaign_id,
        cr.campaign_name,
        cr.campaign_type,
        cr.campaign_status,
        cr.campaign_start_date,
        cr.campaign_end_date,
        cr.campaign_duration_days,
        
        -- Investment metrics
        cr.actual_cost,
        cr.budgeted_cost,
        cr.expected_revenue,
        cr.budgeted_cost - cr.actual_cost as budget_variance,
        
        -- Lead funnel metrics
        cr.total_leads as leads_generated,
        0 as leads_qualified,
        cr.converted_leads as leads_converted,
        case
            when cr.total_leads > 0
            then cast(0 as decimal(10,4)) / cr.total_leads
            else 0
        end as qualification_rate,
        
        -- Opportunity funnel metrics
        cr.total_opportunities as opportunities_created,
        cr.won_opportunities as opportunities_won,
        cr.lost_opportunities as opportunities_lost,
        case
            when cr.converted_leads > 0
            then cast(cr.total_opportunities as decimal(10,4)) / cr.converted_leads
            else 0
        end as lead_to_opp_rate,
        
        -- Revenue metrics
        cr.total_won_revenue as revenue_won,
        cr.pipeline_value,
        cr.avg_won_deal_size as avg_deal_size,
        
        -- Efficiency metrics
        cr.lead_conversion_rate_pct / 100.0 as lead_conversion_rate,
        cr.opportunity_win_rate_pct / 100.0 as opportunity_win_rate,
        cr.cost_per_lead,
        cr.cost_per_won_opportunity as cost_per_opportunity,
        case
            when cr.won_opportunities > 0
            then cr.actual_cost / cr.won_opportunities
            else 0
        end as cost_per_customer,
        
        -- ROI metrics
        cr.roi_percentage / 100.0 as roi,
        case
            when cr.actual_cost > 0
            then (cr.total_won_revenue / cr.actual_cost) - 1
            else 0
        end as romi,  -- Return on Marketing Investment
        
        -- Campaign effectiveness score (composite metric)
        (cr.lead_conversion_rate_pct * 0.3) +
        (cr.opportunity_win_rate_pct * 0.3) +
        (case when cr.roi_percentage > 0 then least(cr.roi_percentage / 10.0, 40) else 0 end) as effectiveness_score,
        
        -- Flags
        case when cr.campaign_end_date < current_date then true else false end as is_completed,
        cr.is_profitable,
        case when cr.actual_cost > cr.budgeted_cost and cr.budgeted_cost > 0 then true else false end as is_over_budget,
        case when cr.total_leads >= 100 then true else false end as high_volume_campaign,
        case when cr.roi_percentage >= 300.0 then true else false end as high_roi_campaign,
        
        -- Performance tier
        case
            when cr.roi_percentage >= 500.0 then 'Excellent'
            when cr.roi_percentage >= 300.0 then 'Good'
            when cr.roi_percentage >= 100.0 then 'Acceptable'
            when cr.roi_percentage >= 0 then 'Break Even'
            else 'Loss'
        end as roi_tier,
        
        current_timestamp as dbt_updated_at
        
    from campaign_response cr
)

select * from final
