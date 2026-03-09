{{
    config(
        materialized='ephemeral',
        tags=['ephemeral', 'helper', 'metrics']
    )
}}

{#
    Ephemeral model providing standard metric calculations.
    
    This model calculates common KPIs that are used across multiple aggregate models,
    promoting consistency and DRY principles. Exists only as a CTE in dependent models.
    
    Used by:
    - agg_business_metrics_monthly
    - agg_sales_rep_performance_monthly
    - Various ad-hoc analyses
#}

with opportunities as (
    select * from {{ ref('int_opportunity_base') }}
),

cases as (
    select * from {{ ref('int_case_base') }}
),

leads as (
    select * from {{ ref('stg_salesforce__lead') }}
    where not isdeleted
),

-- Opportunity metrics
opp_metrics as (
    select
        date_trunc('month', createddate) as metric_month,
        count(*) as opportunities_created,
        count(case when isclosed then 1 end) as opportunities_closed,
        count(case when iswon then 1 end) as opportunities_won,
        count(case when isclosed and not iswon then 1 end) as opportunities_lost,
        sum(case when iswon then amount else 0 end) as revenue_won,
        sum(case when not isclosed then amount else 0 end) as open_pipeline_value,
        avg(case when iswon then amount end) as avg_deal_size_won
    from opportunities
    group by 1
),

-- Case metrics
case_metrics as (
    select
        date_trunc('month', createddate) as metric_month,
        count(*) as cases_opened,
        count(case when isclosed then 1 end) as cases_closed,
        count(case when isescalated then 1 end) as cases_escalated,
        count(case when status = 'Closed' then 1 end) as cases_resolved
    from cases
    group by 1
),

-- Lead metrics
lead_metrics as (
    select
        date_trunc('month', createddate) as metric_month,
        count(*) as leads_created,
        count(case when isconverted then 1 end) as leads_converted,
        count(case when status = 'Qualified' then 1 end) as leads_qualified
    from leads
    group by 1
)

-- Combine all metrics
select
    coalesce(om.metric_month, cm.metric_month, lm.metric_month) as metric_month,
    
    -- Opportunity metrics
    coalesce(om.opportunities_created, 0) as opportunities_created,
    coalesce(om.opportunities_closed, 0) as opportunities_closed,
    coalesce(om.opportunities_won, 0) as opportunities_won,
    coalesce(om.opportunities_lost, 0) as opportunities_lost,
    coalesce(om.revenue_won, 0) as revenue_won,
    coalesce(om.open_pipeline_value, 0) as open_pipeline_value,
    coalesce(om.avg_deal_size_won, 0) as avg_deal_size_won,
    
    -- Win rate calculation
    case 
        when coalesce(om.opportunities_closed, 0) > 0 
        then coalesce(om.opportunities_won, 0)::decimal / om.opportunities_closed 
        else 0 
    end as win_rate,
    
    -- Case metrics
    coalesce(cm.cases_opened, 0) as cases_opened,
    coalesce(cm.cases_closed, 0) as cases_closed,
    coalesce(cm.cases_escalated, 0) as cases_escalated,
    coalesce(cm.cases_resolved, 0) as cases_resolved,
    
    -- Lead metrics
    coalesce(lm.leads_created, 0) as leads_created,
    coalesce(lm.leads_converted, 0) as leads_converted,
    coalesce(lm.leads_qualified, 0) as leads_qualified,
    
    -- Lead conversion rate
    case 
        when coalesce(lm.leads_created, 0) > 0 
        then coalesce(lm.leads_converted, 0)::decimal / lm.leads_created 
        else 0 
    end as lead_conversion_rate

from opp_metrics om
full outer join case_metrics cm using (metric_month)
full outer join lead_metrics lm using (metric_month)
