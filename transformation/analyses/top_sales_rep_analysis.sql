-- Identify top-performing sales reps for recognition 

with rep_performance as (
    select
        u.user_id,
        u.full_name,
        u.user_role_name,
        u.department,
        u.manager_name,
        count(distinct sp.metrics_month) as months_active, -- Aggregate metrics
        sum(sp.total_revenue) as total_revenue,
        sum(sp.deals_won) as total_deals_won,
        avg(sp.win_rate) as avg_win_rate,
        avg(sp.quota_attainment_pct) as avg_quota_attainment,
        avg(sp.pipeline_value) as avg_pipeline_value,
        sum(case when sp.metrics_month >= current_date - interval '3 months' 
            then sp.total_revenue else 0 end) as recent_revenue, -- Recent performance (last 3 months)
        avg(case when sp.metrics_month >= current_date - interval '3 months' 
            then sp.win_rate else null end) as recent_win_rate        
    from {{ ref('agg_sales_rep_performance_monthly') }} sp
    join {{ ref('dim_user') }} u 
        on sp.user_key = u.user_key
    where sp.metrics_month >= current_date - interval '12 months'
    group by 1, 2, 3, 4, 5
),

performance_tiers as (
    select
        *,
        -- Tiering logic
        case
            when total_revenue >= 2000000 and avg_quota_attainment >= 120 then 'Elite'
            when total_revenue >= 1000000 and avg_quota_attainment >= 100 then 'Top Performer'
            when total_revenue >= 500000 and avg_quota_attainment >= 80 then 'Solid Performer'
            when avg_quota_attainment >= 60 then 'Developing'
            else 'Needs Support'
        end as performance_tier,                
        row_number() over (partition by user_role_name order by total_revenue desc) as role_rank, -- Rank within role
        row_number() over (order by total_revenue desc) as overall_rank -- Overall rank        
    from rep_performance
)

select
    overall_rank,
    role_rank,
    user_id,
    full_name,
    user_role_name,
    manager_name,
    performance_tier,
    months_active, -- Metrics
    total_deals_won,
    round(total_revenue, 2) as total_revenue,
    round(recent_revenue, 2) as recent_3mo_revenue,
    round(avg_win_rate * 100, 1) as avg_win_rate_pct,
    round(recent_win_rate * 100, 1) as recent_win_rate_pct,
    round(avg_quota_attainment, 1) as avg_quota_attainment_pct,
    round(avg_pipeline_value, 2) as avg_pipeline_value,
    case
        when recent_win_rate > avg_win_rate then 'Improving'
        when recent_win_rate < avg_win_rate then 'Declining'
        else 'Stable'
    end as trend -- Insights    
from performance_tiers
where performance_tier in ('Elite', 'Top Performer', 'Solid Performer')
order by total_revenue desc
limit 50

