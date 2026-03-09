{{
    config(
        materialized='incremental',
        unique_key='rep_month_key',
        on_schema_change='fail',
        tags=['aggregate', 'sales', 'monthly']
    )
}}

with opportunities as (
    select * from {{ ref('fct_opportunity') }}
),

users as (
    select 
        user_key,
        user_id,
        username,
        user_name,
        role_name,
        is_active
    from {{ ref('dim_user') }}
),

-- Monthly opportunity metrics per sales rep
rep_opportunities_monthly as (
    select
        owner_key as user_key,
        date_trunc('month', created_date) as metrics_month,
        
        -- Pipeline metrics
        count(case when not is_closed then 1 end) as deals_in_progress,
        sum(case when not is_closed then amount else 0 end) as pipeline_value,
        avg(case when not is_closed then {{ dbt.datediff('created_date', 'current_date', 'day') }} end) as avg_deal_age_days,
        
        -- Closed metrics
        count(case when is_closed then 1 end) as deals_closed,
        count(case when is_won then 1 end) as deals_won,
        count(case when is_closed and not is_won then 1 end) as deals_lost,
        
        -- Revenue metrics
        sum(case when is_won then amount else 0 end) as total_revenue,
        avg(case when is_won then amount end) as avg_deal_size,
        avg(case when is_won then days_to_close end) as avg_days_to_close,
        
        -- Win rate
        case
            when count(case when is_closed then 1 end) > 0
            then cast(count(case when is_won then 1 end) as decimal(10,4)) / count(case when is_closed then 1 end)
            else 0
        end as win_rate,
        
        -- Conversion rate (created to won)
        case
            when count(*) > 0
            then cast(count(case when is_won then 1 end) as decimal(10,4)) / count(*)
            else 0
        end as conversion_rate,
        
        -- Velocity metrics
        count(*) as opportunities_created
        
    from opportunities
    where owner_key != '-1'
    {% if is_incremental() %}
        and created_date >= (select max(metrics_month) - interval '3 months' from {{ this }})
    {% endif %}
    group by owner_key, date_trunc('month', created_date)
),

-- Calculate quarterly quota attainment (example - assuming $100k monthly quota)
quota_metrics as (
    select
        user_key,
        metrics_month,
        total_revenue,
        100000 as monthly_quota,
        case
            when 100000 > 0
            then (total_revenue / 100000) * 100
            else 0
        end as quota_attainment_pct
    from rep_opportunities_monthly
),

-- Combine metrics with user attributes
final as (
    select
        -- Surrogate key
        {{ dbt_utils.generate_surrogate_key(['rom.user_key', 'rom.metrics_month']) }} as rep_month_key,
        
        -- Dimensions
        rom.user_key,
        rom.metrics_month,
        u.user_id,
        u.username,
        u.user_name,
        u.role_name,
        
        -- Pipeline metrics
        rom.deals_in_progress,
        rom.pipeline_value,
        rom.avg_deal_age_days,
        
        -- Closed metrics
        rom.deals_closed,
        rom.deals_won,
        rom.deals_lost,
        
        -- Revenue metrics
        rom.total_revenue,
        rom.avg_deal_size,
        rom.avg_days_to_close,
        
        -- Performance metrics
        rom.win_rate,
        rom.conversion_rate,
        rom.opportunities_created,
        
        -- Quota metrics
        qm.monthly_quota,
        qm.quota_attainment_pct,
        case when qm.quota_attainment_pct >= 100 then true else false end as quota_achieved,
        
        -- Productivity score (simple calculation)
        (rom.deals_won * 100 + rom.opportunities_created * 10) as productivity_score,
        
        -- Activity flags
        case when rom.opportunities_created >= 10 then true else false end as high_activity,
        case when rom.win_rate >= 0.30 then true else false end as high_win_rate,
        
        current_timestamp as dbt_updated_at
        
    from rep_opportunities_monthly rom
    left join users u on rom.user_key = u.user_key
    left join quota_metrics qm on rom.user_key = qm.user_key and rom.metrics_month = qm.metrics_month
    where u.is_active
)

select * from final
