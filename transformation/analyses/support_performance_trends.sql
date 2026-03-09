-- Analyze support team performance trends, identify capacity issues, forecast needs

with daily_metrics as (
    select
        metric_date,
        cases_opened,
        cases_closed,
        backlog_size,
        avg_resolution_days,
        sla_compliance_rate,
        cases_within_sla,
        cases_breached_sla,
        cases_opened - cases_closed as net_case_change, -- Calculate net change   
        avg(cases_opened) over (
            order by metric_date 
            rows between 6 preceding and current row
        ) as cases_opened_7day_avg, -- Moving averages (7-day)        
        avg(cases_closed) over (
            order by metric_date 
            rows between 6 preceding and current row
        ) as cases_closed_7day_avg,        
        avg(backlog_size) over (
            order by metric_date 
            rows between 6 preceding and current row
        ) as backlog_7day_avg,        
        avg(sla_compliance_rate) over (
            order by metric_date 
            rows between 6 preceding and current row
        ) as sla_compliance_7day_avg,        
        lag(backlog_size, 30) over (order by metric_date) as backlog_30days_ago, -- Month-over-month comparison
        lag(sla_compliance_rate, 30) over (order by metric_date) as sla_rate_30days_ago        
    from {{ ref('agg_support_metrics_daily') }}
    where metric_date >= current_date - interval '90 days'
),

weekly_rollup as (
    select
        date_trunc('week', metric_date) as week_start,
        sum(cases_opened) as weekly_cases_opened, -- Volume metrics
        sum(cases_closed) as weekly_cases_closed,
        sum(net_case_change) as weekly_net_change,
        avg(backlog_size) as avg_backlog,
        max(backlog_size) as peak_backlog,
        avg(avg_resolution_days) as avg_resolution_days, -- Quality metrics
        avg(sla_compliance_rate) as avg_sla_compliance_rate,
        sum(cases_within_sla) as total_within_sla,
        sum(cases_breached_sla) as total_breached_sla,
        avg(cases_opened_7day_avg) as weekly_cases_opened_trend, -- Trends
        avg(cases_closed_7day_avg) as weekly_cases_closed_trend        
    from daily_metrics
    group by 1
),

analysis as (
    select
        week_start,
        weekly_cases_opened,
        weekly_cases_closed,
        weekly_net_change,
        round(avg_backlog, 0) as avg_backlog,
        peak_backlog,
        round(avg_resolution_days, 2) as avg_resolution_days,
        round(avg_sla_compliance_rate * 100, 1) as avg_sla_compliance_pct,
        total_within_sla,
        total_breached_sla,
        lag(weekly_cases_opened, 1) over (order by week_start) as prev_week_opened, -- Week-over-week change
        lag(avg_backlog, 1) over (order by week_start) as prev_week_backlog,
        case
            when weekly_cases_closed > 0 
            then round(cast(weekly_cases_opened as decimal) / weekly_cases_closed * 100, 1)
            else null
        end as capacity_utilization_pct, -- Capacity utilization (opened vs closed)
        case
            when weekly_net_change > 10 then 'Growing Backlog - Capacity Issue'
            when weekly_net_change < -10 then 'Reducing Backlog - Good'
            else 'Stable'
        end as backlog_trend, -- Trend indicators
        case
            when avg_sla_compliance_rate >= 0.95 then 'Excellent'
            when avg_sla_compliance_rate >= 0.90 then 'Good'
            when avg_sla_compliance_rate >= 0.80 then 'Fair'
            else 'Poor - Action Needed'
        end as sla_status
        
    from weekly_rollup
)

select
    week_start,
    weekly_cases_opened, -- Volume metrics
    weekly_cases_closed,
    weekly_net_change,
    avg_backlog,
    peak_backlog,
    weekly_cases_opened - prev_week_opened as wow_opened_change, -- Week-over-week change
    round((weekly_cases_opened - prev_week_opened) / nullif(prev_week_opened, 0) * 100, 1) as wow_opened_change_pct,
    avg_backlog - prev_week_backlog as wow_backlog_change,
    avg_resolution_days, -- Quality metrics
    avg_sla_compliance_pct,
    total_within_sla,
    total_breached_sla,
    capacity_utilization_pct, -- Capacity analysis
    case
        when capacity_utilization_pct > 110 then 'Over Capacity - Hiring Needed'
        when capacity_utilization_pct > 100 then 'At Capacity - Monitor'
        when capacity_utilization_pct >= 90 then 'Healthy Utilization'
        else 'Under Utilized'
    end as capacity_status,
    backlog_trend, -- Trend summary
    sla_status,
    case
        when avg_backlog > 100 and backlog_trend = 'Growing Backlog - Capacity Issue'
        then 'Critical - Immediate Action Required'
        when avg_backlog > 75 and capacity_utilization_pct > 105
        then 'Warning - Consider Staffing'
        else 'Normal Operations'
    end as alert_level -- Forecasting helpers
from analysis
order by week_start desc
