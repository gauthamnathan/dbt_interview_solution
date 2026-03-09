-- Identify highest ROI campaigns and understand what makes them successful

with campaign_metrics as (
    select
        c.campaign_id,
        c.campaign_name,
        c.campaign_type,
        c.campaign_status,
        c.budgeted_cost,
        c.actual_cost,
        cr.leads_generated, -- Campaign response metrics
        cr.leads_converted,
        cr.leads_qualified,
        cr.opportunities_created,
        cr.opportunities_won,
        cr.revenue_won,
        cr.pipeline_value,
        cr.cost_per_lead,
        cr.cost_per_opportunity,
        cr.roi,
        cr.lead_conversion_rate,
        cr.opportunity_win_rate,   
        c.budgeted_cost - c.actual_cost as budget_variance, -- Budget performance
        case 
            when c.budgeted_cost > 0 
            then (c.budgeted_cost - c.actual_cost) / c.budgeted_cost 
            else 0 
        end as budget_variance_pct,
        
        
        datediff('day', c.start_date, c.end_date) as campaign_duration_days, -- Time metrics
        c.start_date,
        c.end_date
        
    from {{ ref('dim_campaign') }} c
    left join {{ ref('fct_campaign_response') }} cr
        on c.campaign_key = cr.campaign_key
    where c.is_completed = true
        and c.actual_cost > 0  -- Only campaigns with investment
),

campaign_analysis as (
    select
        *,   
        case -- Efficiency scores (normalized 0-100)
            when roi >= 5 then 100
            when roi >= 3 then 80
            when roi >= 1 then 60
            when roi >= 0 then 40
            else 20
        end as roi_score,
        case
            when cost_per_lead <= 50 then 100
            when cost_per_lead <= 100 then 80
            when cost_per_lead <= 200 then 60
            when cost_per_lead <= 500 then 40
            else 20
        end as cpl_score,
        case
            when lead_conversion_rate >= 0.5 then 100
            when lead_conversion_rate >= 0.3 then 80
            when lead_conversion_rate >= 0.15 then 60
            when lead_conversion_rate >= 0.05 then 40
            else 20
        end as conversion_score,        
        -- Overall campaign effectiveness (weighted)
        (
            case when roi >= 5 then 100 when roi >= 3 then 80 when roi >= 1 then 60 when roi >= 0 then 40 else 20 end * 0.5 +  -- ROI is 50%
            case when cost_per_lead <= 50 then 100 when cost_per_lead <= 100 then 80 when cost_per_lead <= 200 then 60 when cost_per_lead <= 500 then 40 else 20 end * 0.25 +  -- CPL is 25%
            case when lead_conversion_rate >= 0.5 then 100 when lead_conversion_rate >= 0.3 then 80 when lead_conversion_rate >= 0.15 then 60 when lead_conversion_rate >= 0.05 then 40 else 20 end * 0.25  -- Conversion is 25%
        ) as effectiveness_score
        
    from campaign_metrics
),

ranked_campaigns as (
    select
        *,
        row_number() over (partition by campaign_type order by effectiveness_score desc) as rank_in_type,
        row_number() over (order by effectiveness_score desc) as overall_rank
    from campaign_analysis
)

select
    overall_rank,
    rank_in_type,
    campaign_id,
    campaign_name,
    campaign_type,
    campaign_status,
    round(actual_cost, 2) as actual_cost, -- Financial metrics
    round(budgeted_cost, 2) as budgeted_cost,
    round(budget_variance, 2) as budget_variance,
    round(budget_variance_pct * 100, 1) as budget_variance_pct,
    round(revenue_won, 2) as revenue_won,
    round(roi, 2) as roi,
    leads_generated, -- Funnel metrics
    leads_qualified,
    leads_converted,
    opportunities_created,
    opportunities_won,
    round(lead_conversion_rate * 100, 1) as lead_conversion_pct,
    round(opportunity_win_rate * 100, 1) as opportunity_win_pct,
    round(cost_per_lead, 2) as cost_per_lead, -- Efficiency metrics
    round(cost_per_opportunity, 2) as cost_per_opportunity,
    round(revenue_won / nullif(opportunities_won, 0), 2) as avg_deal_size,
    round(effectiveness_score, 1) as effectiveness_score, -- Scores
    roi_score,
    cpl_score,
    conversion_score,
    campaign_duration_days, -- Timeline
    start_date,
    end_date,
    case -- Insights
        when effectiveness_score >= 80 then 'Best Practice - Replicate'
        when effectiveness_score >= 60 then 'Solid - Optimize'
        when effectiveness_score >= 40 then 'Mixed Results - Review'
        else 'Poor Performance - Investigate'
    end as recommendation
from ranked_campaigns
where overall_rank <= 30  -- Top 30 campaigns
order by effectiveness_score desc
