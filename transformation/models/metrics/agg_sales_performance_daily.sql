{{
    config(
        materialized='incremental',
        unique_key='metric_date',
        on_schema_change='fail',
        tags=['aggregate', 'sales', 'daily'],
        pre_hook=[
            "{{ log('Running incremental update for sales performance metrics', info=True) }}",
            "{{ log('Lookback window: ' ~ var('lookback_days', 90) ~ ' days', info=True) }}"
        ],
        post_hook=[
            "{{ log_model_run_stats() }}",
            "{% if target.name == 'prod' %}CREATE INDEX IF NOT EXISTS idx_sales_perf_date ON {{ this }} (metric_date){% endif %}"
        ]
    )
}}

with opportunities as (
    select * from {{ ref('fct_opportunity') }}
    
    {% if is_incremental() %}
        -- Only process recent data in incremental runs
        where created_date >= (
            select max(metric_date) - interval '7 days'
            from {{ this }}
        )
        or close_date >= (
            select max(metric_date) - interval '7 days'
            from {{ this }}
        )
    {% endif %}
),

dim_date as (
    select date_day from {{ ref('dim_date') }}
),

-- Daily opportunity creation metrics
daily_created as (
    select
        created_date as metric_date,
        count(*) as opportunities_created,
        sum(amount) as created_pipeline_value,
        avg(amount) as avg_created_deal_size,
        count(distinct account_key) as accounts_with_new_opps
    from opportunities
    group by created_date
),

-- Daily opportunity close metrics
daily_closed as (
    select
        close_date as metric_date,
        count(*) as opportunities_closed,
        count(case when is_won then 1 end) as opportunities_won,
        count(case when is_closed and not is_won then 1 end) as opportunities_lost,
        
        sum(case when is_won then amount else 0 end) as revenue_closed_won,
        sum(case when is_closed then amount else 0 end) as total_closed_value,
        
        avg(case when is_won then amount end) as avg_won_deal_size,
        avg(case when is_closed then amount end) as avg_closed_deal_size,
        
        count(distinct case when is_won then account_key end) as accounts_won
    from opportunities
    where is_closed
    group by close_date
),

-- Daily pipeline snapshot (outstanding opportunities)
daily_pipeline as (
    select
        d.date_day as metric_date,
        count(o.opportunity_key) as open_opportunities,
        sum(o.amount) as total_pipeline_value,
        avg(o.amount) as avg_pipeline_deal_size,
        sum(o.amount * o.probability / 100.0) as weighted_pipeline_value,
        
        -- By stage category
        count(case when o.stage_name like '%Prospect%' or o.stage_name like '%Qualif%' then 1 end) as early_stage_opps,
        count(case when o.stage_name like '%Proposal%' or o.stage_name like '%Negotiat%' then 1 end) as late_stage_opps,
        
        sum(case when o.stage_name like '%Prospect%' or o.stage_name like '%Qualif%' then o.amount else 0 end) as early_stage_value,
        sum(case when o.stage_name like '%Proposal%' or o.stage_name like '%Negotiat%' then o.amount else 0 end) as late_stage_value,
        
        -- Age analysis
        avg(datediff('day', o.created_date, d.date_day)) as avg_opportunity_age_days,
        count(case when datediff('day', o.created_date, d.date_day) > 90 then 1 end) as stale_opportunities_90d
        
    from dim_date d
    left join opportunities o
        on d.date_day >= o.created_date
        and (o.close_date is null or d.date_day < o.close_date)
        and not o.is_closed
    
    {% if is_incremental() %}
        where d.date_day >= (
            select max(metric_date) - interval '7 days'
            from {{ this }}
        )
    {% endif %}
    
    group by d.date_day
),

-- Combine all daily metrics
combined_metrics as (
    select
        coalesce(dc.metric_date, dcl.metric_date, dp.metric_date) as metric_date,
        
        -- Creation metrics
        coalesce(dc.opportunities_created, 0) as opportunities_created,
        coalesce(dc.created_pipeline_value, 0) as created_pipeline_value,
        coalesce(dc.avg_created_deal_size, 0) as avg_created_deal_size,
        coalesce(dc.accounts_with_new_opps, 0) as accounts_with_new_opps,
        
        -- Close metrics
        coalesce(dcl.opportunities_closed, 0) as opportunities_closed,
        coalesce(dcl.opportunities_won, 0) as opportunities_won,
        coalesce(dcl.opportunities_lost, 0) as opportunities_lost,
        coalesce(dcl.revenue_closed_won, 0) as revenue_closed_won,
        coalesce(dcl.total_closed_value, 0) as total_closed_value,
        coalesce(dcl.avg_won_deal_size, 0) as avg_won_deal_size,
        coalesce(dcl.avg_closed_deal_size, 0) as avg_closed_deal_size,
        coalesce(dcl.accounts_won, 0) as accounts_won,
        
        -- Pipeline snapshot metrics
        coalesce(dp.open_opportunities, 0) as open_opportunities,
        coalesce(dp.total_pipeline_value, 0) as total_pipeline_value,
        coalesce(dp.avg_pipeline_deal_size, 0) as avg_pipeline_deal_size,
        coalesce(dp.weighted_pipeline_value, 0) as weighted_pipeline_value,
        coalesce(dp.early_stage_opps, 0) as early_stage_opps,
        coalesce(dp.late_stage_opps, 0) as late_stage_opps,
        coalesce(dp.early_stage_value, 0) as early_stage_value,
        coalesce(dp.late_stage_value, 0) as late_stage_value,
        coalesce(dp.avg_opportunity_age_days, 0) as avg_opportunity_age_days,
        coalesce(dp.stale_opportunities_90d, 0) as stale_opportunities_90d
        
    from daily_created dc
    full outer join daily_closed dcl
        on dc.metric_date = dcl.metric_date
    full outer join daily_pipeline dp
        on coalesce(dc.metric_date, dcl.metric_date) = dp.metric_date
),

-- Add calculated KPIs
final as (
    select
        metric_date,
        
        -- Creation metrics
        opportunities_created,
        created_pipeline_value,
        avg_created_deal_size,
        accounts_with_new_opps,
        
        -- Close metrics
        opportunities_closed,
        opportunities_won,
        opportunities_lost,
        revenue_closed_won,
        total_closed_value,
        avg_won_deal_size,
        avg_closed_deal_size,
        accounts_won,
        
        -- Win rate
        case 
            when opportunities_closed > 0 
            then round(100.0 * opportunities_won / opportunities_closed, 2) 
            else 0 
        end as win_rate_pct,
        
        -- Pipeline metrics
        open_opportunities,
        total_pipeline_value,
        avg_pipeline_deal_size,
        weighted_pipeline_value,
        early_stage_opps,
        late_stage_opps,
        early_stage_value,
        late_stage_value,
        avg_opportunity_age_days,
        stale_opportunities_90d,
        
        -- Pipeline health indicators
        case 
            when open_opportunities > 0 
            then round(100.0 * late_stage_opps / open_opportunities, 2) 
            else 0 
        end as late_stage_pct,
        
        case 
            when open_opportunities > 0 
            then round(100.0 * stale_opportunities_90d / open_opportunities, 2) 
            else 0 
        end as stale_pipeline_pct,
        
        -- Coverage ratio (pipeline vs monthly revenue target - example: 3x coverage)
        case 
            when revenue_closed_won > 0 
            then round(total_pipeline_value / (revenue_closed_won * 30), 2) 
            else 0 
        end as pipeline_coverage_ratio,
        
        -- Record metadata
        current_timestamp as last_updated_at
        
    from combined_metrics
)

select * from final
where metric_date is not null
order by metric_date desc
