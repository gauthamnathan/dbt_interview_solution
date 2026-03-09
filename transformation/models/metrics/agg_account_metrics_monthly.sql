{{
    config(
        materialized='incremental',
        unique_key='account_month_key',
        on_schema_change='fail',
        tags=['aggregate', 'account', 'monthly']
    )
}}

with accounts as (
    select * from {{ ref('dim_account') }}
),

opportunities as (
    select * from {{ ref('fct_opportunity') }}
),

cases as (
    select * from {{ ref('fct_case') }}
),

-- Calculate monthly opportunity metrics per account
account_opportunities_monthly as (
    select
        account_key,
        date_trunc('month', created_date) as metrics_month,
        
        -- Opportunity counts
        count(*) as opportunities_created,
        count(case when is_won then 1 end) as opportunities_won,
        count(case when is_closed and not is_won then 1 end) as opportunities_lost,
        count(case when not is_closed then 1 end) as opportunities_open,
        
        -- Revenue metrics
        sum(case when is_won then amount else 0 end) as total_revenue,
        sum(case when not is_closed then amount else 0 end) as pipeline_value,
        avg(case when is_won then amount end) as avg_deal_size_won,
        avg(case when not is_closed then days_to_close end) as avg_days_to_close,
        
        -- Win rate
        case
            when count(*) > 0 
            then cast(count(case when is_won then 1 end) as decimal(10,4)) / count(*)
            else 0
        end as win_rate
        
    from opportunities
    where account_key != '-1'
    {% if is_incremental() %}
        and created_date >= (select max(metrics_month) - interval '3 months' from {{ this }})
    {% endif %}
    group by account_key, date_trunc('month', created_date)
),

-- Calculate monthly case metrics per account  
account_cases_monthly as (
    select
        account_key,
        date_trunc('month', created_date) as metrics_month,
        
        -- Case counts
        count(*) as cases_opened,
        count(case when is_closed then 1 end) as cases_closed,
        count(case when not is_closed then 1 end) as cases_open,
        count(case when priority = 'High' or priority = 'Critical' then 1 end) as cases_high_priority,
        
        -- Resolution metrics
        avg(case when is_closed then hours_to_resolution / 24.0 end) as avg_resolution_days,
        max(case when is_closed then hours_to_resolution / 24.0 end) as max_resolution_days,
        
        -- Reopening rate
        case
            when count(case when is_closed then 1 end) > 0
            then cast(count(case when false then 1 end) as decimal(10,4)) / count(case when is_closed then 1 end)
            else 0
        end as reopen_rate
        
    from cases
    where account_key != '-1'
    {% if is_incremental() %}
        and created_date >= (select max(metrics_month) - interval '3 months' from {{ this }})
    {% endif %}
    group by account_key, date_trunc('month', created_date)
),

-- Get account attributes
account_attributes as (
    select
        account_key,
        account_id,
        account_name,
        account_type,
        account_segment,
        industry,
        annual_revenue,
        billing_country,
        billing_state
    from accounts
),

-- Combine all metrics
combined_metrics as (
    select
        -- Surrogate key
        {{ dbt_utils.generate_surrogate_key(['coalesce(o.account_key, c.account_key)', 'coalesce(o.metrics_month, c.metrics_month)']) }} as account_month_key,
        
        -- Dimensions
        coalesce(o.account_key, c.account_key) as account_key,
        coalesce(o.metrics_month, c.metrics_month) as metrics_month,
        
        -- Opportunity metrics
        coalesce(o.opportunities_created, 0) as opportunities_created,
        coalesce(o.opportunities_won, 0) as opportunities_won,
        coalesce(o.opportunities_lost, 0) as opportunities_lost,
        coalesce(o.opportunities_open, 0) as opportunities_open,
        coalesce(o.total_revenue, 0) as total_revenue,
        coalesce(o.pipeline_value, 0) as pipeline_value,
        coalesce(o.avg_deal_size_won, 0) as avg_deal_size_won,
        coalesce(o.avg_days_to_close, 0) as avg_days_to_close,
        coalesce(o.win_rate, 0) as win_rate,
        
        -- Case metrics
        coalesce(c.cases_opened, 0) as cases_opened,
        coalesce(c.cases_closed, 0) as cases_closed,
        coalesce(c.cases_open, 0) as cases_open,
        coalesce(c.cases_high_priority, 0) as cases_high_priority,
        coalesce(c.avg_resolution_days, 0) as avg_resolution_days,
        coalesce(c.max_resolution_days, 0) as max_resolution_days,
        coalesce(c.reopen_rate, 0) as reopen_rate,
        
        -- Engagement score (simple calculation)
        (coalesce(o.opportunities_created, 0) * 10 + 
         coalesce(o.opportunities_won, 0) * 50 - 
         coalesce(c.cases_high_priority, 0) * 5) as engagement_score,
        
        current_timestamp as dbt_updated_at
        
    from account_opportunities_monthly o
    full outer join account_cases_monthly c
        on o.account_key = c.account_key
        and o.metrics_month = c.metrics_month
),

final as (
    select
        cm.*,
        a.account_id,
        a.account_name,
        a.account_type,
        a.account_segment,
        a.industry,
        a.annual_revenue,
        a.billing_country,
        a.billing_state
    from combined_metrics cm
    left join account_attributes a on cm.account_key = a.account_key
)

select * from final
