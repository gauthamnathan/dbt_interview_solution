{{
    config(
        materialized='incremental',
        unique_key='date_key',
        on_schema_change='fail',
        tags=['aggregate', 'support', 'daily']
    )
}}

with cases as (
    select * from {{ ref('fct_case') }}
),

-- Daily case volume metrics
daily_volume as (
    select
        created_date as metric_date,
        
        -- Volume metrics
        count(*) as cases_opened,
        count(case when is_closed then 1 end) as cases_closed,
        count(case when not is_closed then 1 end) as cases_still_open,
        
        -- Priority distribution
        count(case when priority = 'Critical' then 1 end) as cases_critical,
        count(case when priority = 'High' then 1 end) as cases_high,
        count(case when priority = 'Medium' then 1 end) as cases_medium,
        count(case when priority = 'Low' then 1 end) as cases_low,
        
        -- Type distribution
        count(case when case_type = 'Problem' then 1 end) as cases_problem,
        count(case when case_type = 'Question' then 1 end) as cases_question,
        count(case when case_type = 'Feature Request' then 1 end) as cases_feature_request,
        
        -- Origin distribution
        count(case when origin = 'Phone' then 1 end) as cases_phone,
        count(case when origin = 'Email' then 1 end) as cases_email,
        count(case when origin = 'Web' then 1 end) as cases_web
        
    from cases
    {% if is_incremental() %}
        where created_date >= (select max(metric_date) - interval '30 days' from {{ this }})
    {% endif %}
    group by created_date
),

-- Daily resolution metrics (for cases closed on this day)
daily_resolution as (
    select
        closed_date as metric_date,
        
        -- Resolution time metrics
        avg(hours_to_resolution / 24.0) as avg_resolution_days,
        percentile_cont(0.5) within group (order by hours_to_resolution / 24.0) as median_resolution_days,
        max(hours_to_resolution / 24.0) as max_resolution_days,
        min(hours_to_resolution / 24.0) as min_resolution_days,
        
        -- SLA metrics (assuming 2 days for high priority, 5 days for others)
        count(case 
            when priority in ('Critical', 'High') and hours_to_resolution / 24.0 <= 2 then 1
            when priority in ('Medium', 'Low') and hours_to_resolution / 24.0 <= 5 then 1
        end) as cases_within_sla,
        
        count(case 
            when priority in ('Critical', 'High') and hours_to_resolution / 24.0 > 2 then 1
            when priority in ('Medium', 'Low') and hours_to_resolution / 24.0 > 5 then 1
        end) as cases_breached_sla,
        
        -- Reopened cases
        count(case when false then 1 end) as cases_reopened,
        
        -- Escalations (assuming escalated status exists)
        count(case when status = 'Escalated' then 1 end) as cases_escalated
        
    from cases
    where is_closed
    {% if is_incremental() %}
        and closed_date >= (select max(metric_date) - interval '30 days' from {{ this }})
    {% endif %}
    group by closed_date
),

-- Calculate running backlog (cumulative open cases)
backlog_calc as (
    select
        metric_date,
        cases_opened,
        cases_closed,
        cases_still_open,
        sum(cases_opened - coalesce(cases_closed, 0)) over (
            order by metric_date
            rows between unbounded preceding and current row
        ) as backlog_size
    from daily_volume
),

-- Combine all metrics
final as (
    select
        -- Surrogate key
        {{ dbt_utils.generate_surrogate_key(['v.metric_date']) }} as date_key,
        
        -- Dimension
        v.metric_date,
        extract(year from v.metric_date) as year,
        extract(month from v.metric_date) as month,
        extract(dow from v.metric_date) as day_of_week,
        
        -- Volume metrics
        v.cases_opened,
        coalesce(r.cases_within_sla + r.cases_breached_sla, 0) as cases_closed,
        v.cases_still_open,
        b.backlog_size,
        
        -- Priority distribution
        v.cases_critical,
        v.cases_high,
        v.cases_medium,
        v.cases_low,
        
        -- Type distribution
        v.cases_problem,
        v.cases_question,
        v.cases_feature_request,
        
        -- Origin distribution
        v.cases_phone,
        v.cases_email,
        v.cases_web,
        
        -- Resolution metrics
        coalesce(r.avg_resolution_days, 0) as avg_resolution_days,
        coalesce(r.median_resolution_days, 0) as median_resolution_days,
        coalesce(r.max_resolution_days, 0) as max_resolution_days,
        
        -- SLA metrics
        coalesce(r.cases_within_sla, 0) as cases_within_sla,
        coalesce(r.cases_breached_sla, 0) as cases_breached_sla,
        case
            when coalesce(r.cases_within_sla, 0) + coalesce(r.cases_breached_sla, 0) > 0
            then cast(coalesce(r.cases_within_sla, 0) as decimal(10,4)) / 
                 (coalesce(r.cases_within_sla, 0) + coalesce(r.cases_breached_sla, 0))
            else 0
        end as sla_compliance_rate,
        
        -- Quality metrics
        coalesce(r.cases_reopened, 0) as cases_reopened,
        coalesce(r.cases_escalated, 0) as cases_escalated,
        case
            when coalesce(r.cases_within_sla, 0) + coalesce(r.cases_breached_sla, 0) > 0
            then cast(coalesce(r.cases_reopened, 0) as decimal(10,4)) / 
                 (coalesce(r.cases_within_sla, 0) + coalesce(r.cases_breached_sla, 0))
            else 0
        end as reopen_rate,
        
        current_timestamp as dbt_updated_at
        
    from daily_volume v
    left join daily_resolution r on v.metric_date = r.metric_date
    left join backlog_calc b on v.metric_date = b.metric_date
)

select * from final
