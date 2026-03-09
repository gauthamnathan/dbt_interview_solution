{{
    config(
        materialized='incremental',
        unique_key='month_key',
        on_schema_change='fail',
        tags=['aggregate', 'executive', 'monthly']
    )
}}

with opportunities as (
    select * from {{ ref('fct_opportunity') }}
),

cases as (
    select * from {{ ref('fct_case') }}
),

accounts as (
    select * from {{ ref('dim_account') }}
),

leads as (
    select * from {{ ref('fct_lead') }}
),

-- Monthly sales metrics
monthly_sales as (
    select
        date_trunc('month', created_date) as metrics_month,
        
        -- New ARR calculations (for SaaS - assuming annual contracts)
        sum(case 
            when is_won and account_key not in (
                select distinct account_key 
                from {{ ref('fct_opportunity') }} 
                where is_won and created_date < date_trunc('month', created_date)
            )
            then amount 
            else 0 
        end) as new_arr,
        
        -- Total revenue
        sum(case when is_won then amount else 0 end) as total_revenue,
        
        -- Pipeline metrics
        sum(case when not is_closed then amount else 0 end) as new_pipeline_created,
        count(case when is_won then 1 end) as deals_won,
        count(case when is_closed and not is_won then 1 end) as deals_lost,
        avg(case when is_won then amount end) as avg_deal_size,
        
        -- Conversion metrics
        case
            when count(*) > 0
            then cast(count(case when is_won then 1 end) as decimal(10,4)) / count(*)
            else 0
        end as win_rate
        
    from opportunities
    {% if is_incremental() %}
        where created_date >= (select max(metrics_month) - interval '3 months' from {{ this }})
    {% endif %}
    group by date_trunc('month', created_date)
),

-- Monthly customer metrics
monthly_customers as (
    select
        date_trunc('month', a.created_date) as metrics_month,
        
        count(distinct a.account_key) as new_customers,
        count(distinct case when a.annual_revenue >= 1000000 then a.account_key end) as enterprise_customers,
        sum(a.annual_revenue) as total_customer_revenue
        
    from accounts a
    inner join opportunities o on a.account_key = o.account_key
    where o.is_won
    {% if is_incremental() %}
        and a.created_date >= (select max(metrics_month) - interval '3 months' from {{ this }})
    {% endif %}
    group by date_trunc('month', a.created_date)
),

-- Monthly support metrics
monthly_support as (
    select
        date_trunc('month', created_date) as metrics_month,
        
        count(*) as cases_opened,
        count(case when is_closed then 1 end) as cases_closed,
        avg(case when is_closed then hours_to_resolution / 24.0 end) as avg_resolution_days,
        
        -- SLA compliance
        case
            when count(case when is_closed then 1 end) > 0
            then cast(count(case 
                when is_closed and hours_to_resolution / 24.0 <= 5 then 1 
            end) as decimal(10,4)) / count(case when is_closed then 1 end)
            else 0
        end as sla_compliance_rate
        
    from cases
    {% if is_incremental() %}
        where created_date >= (select max(metrics_month) - interval '3 months' from {{ this }})
    {% endif %}
    group by date_trunc('month', created_date)
),

-- Monthly lead metrics
monthly_leads as (
    select
        date_trunc('month', created_date) as metrics_month,
        
        count(*) as leads_created,
        count(case when is_converted then 1 end) as leads_converted,
        
        case
            when count(*) > 0
            then cast(count(case when is_converted then 1 end) as decimal(10,4)) / count(*)
            else 0
        end as lead_conversion_rate
        
    from leads
    {% if is_incremental() %}
        where created_date >= (select max(metrics_month) - interval '3 months' from {{ this }})
    {% endif %}
    group by date_trunc('month', created_date)
),

-- Calculate retention (simplified - comparing month-over-month active customers)
customer_retention as (
    select
        date_trunc('month', o.close_date) as metrics_month,
        count(distinct o.account_key) as active_customers_this_month,
        
        -- Count customers active in previous month
        count(distinct case
            when exists (
                select 1 
                from {{ ref('fct_opportunity') }} prev_o
                where prev_o.account_key = o.account_key
                and prev_o.is_won
                and date_trunc('month', prev_o.close_date) = date_trunc('month', o.close_date) - interval '1 month'
            )
            then o.account_key
        end) as retained_customers
        
    from opportunities o
    where o.is_won
    {% if is_incremental() %}
        and o.close_date >= (select max(metrics_month) - interval '3 months' from {{ this }})
    {% endif %}
    group by date_trunc('month', o.close_date)
),

-- Combine all metrics
final as (
    select
        -- Surrogate key
        {{ dbt_utils.generate_surrogate_key(['coalesce(s.metrics_month, c.metrics_month, sup.metrics_month, l.metrics_month)']) }} as month_key,
        
        -- Dimension
        coalesce(s.metrics_month, c.metrics_month, sup.metrics_month, l.metrics_month) as metrics_month,
        extract(year from coalesce(s.metrics_month, c.metrics_month, sup.metrics_month, l.metrics_month)) as year,
        extract(month from coalesce(s.metrics_month, c.metrics_month, sup.metrics_month, l.metrics_month)) as month,
        extract(quarter from coalesce(s.metrics_month, c.metrics_month, sup.metrics_month, l.metrics_month)) as quarter,
        
        -- Sales metrics
        coalesce(s.new_arr, 0) as new_arr,
        coalesce(s.total_revenue, 0) as total_revenue,
        coalesce(s.new_pipeline_created, 0) as new_pipeline_created,
        coalesce(s.deals_won, 0) as deals_won,
        coalesce(s.deals_lost, 0) as deals_lost,
        coalesce(s.avg_deal_size, 0) as avg_deal_size,
        coalesce(s.win_rate, 0) as win_rate,
        
        -- Customer metrics
        coalesce(c.new_customers, 0) as new_customers,
        coalesce(c.enterprise_customers, 0) as enterprise_customers,
        coalesce(r.active_customers_this_month, 0) as active_customers,
        coalesce(r.retained_customers, 0) as retained_customers,
        
        -- Retention rate
        case
            when coalesce(r.active_customers_this_month, 0) > 0
            then cast(coalesce(r.retained_customers, 0) as decimal(10,4)) / r.active_customers_this_month
            else 0
        end as customer_retention_rate,
        
        -- Support metrics
        coalesce(sup.cases_opened, 0) as cases_opened,
        coalesce(sup.cases_closed, 0) as cases_closed,
        coalesce(sup.avg_resolution_days, 0) as avg_resolution_days,
        coalesce(sup.sla_compliance_rate, 0) as sla_compliance_rate,
        
        -- Lead metrics
        coalesce(l.leads_created, 0) as leads_created,
        coalesce(l.leads_converted, 0) as leads_converted,
        coalesce(l.lead_conversion_rate, 0) as lead_conversion_rate,
        
        -- Health scores (composite metrics)
        (coalesce(s.win_rate, 0) * 30 + 
         case when coalesce(r.active_customers_this_month, 0) > 0 
              then cast(coalesce(r.retained_customers, 0) as decimal(10,4)) / r.active_customers_this_month * 40 
              else 0 end +
         coalesce(sup.sla_compliance_rate, 0) * 20 +
         coalesce(l.lead_conversion_rate, 0) * 10) as business_health_score,
        
        current_timestamp as dbt_updated_at
        
    from monthly_sales s
    full outer join monthly_customers c on s.metrics_month = c.metrics_month
    full outer join monthly_support sup on coalesce(s.metrics_month, c.metrics_month) = sup.metrics_month
    full outer join monthly_leads l on coalesce(s.metrics_month, c.metrics_month, sup.metrics_month) = l.metrics_month
    full outer join customer_retention r on coalesce(s.metrics_month, c.metrics_month, sup.metrics_month, l.metrics_month) = r.metrics_month
)

select * from final
where metrics_month is not null
