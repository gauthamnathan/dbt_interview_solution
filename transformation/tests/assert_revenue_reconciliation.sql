-- Singular test to ensure aggregate revenue matches fact table
-- This catches discrepancies in aggregation logic

with fact_total as (
    select sum(amount) as fact_revenue
    from {{ ref('fct_opportunity') }}
    where is_won = true
),

agg_total as (
    select sum(total_revenue) as agg_revenue
    from {{ ref('agg_account_metrics_monthly') }}
)

select
    fact_revenue,
    agg_revenue,
    abs(fact_revenue - agg_revenue) as variance,
    case 
        when fact_revenue > 0 
        then abs(fact_revenue - agg_revenue) / fact_revenue * 100 
        else 0 
    end as variance_pct
from fact_total
cross join agg_total
where abs(fact_revenue - agg_revenue) > 0.01  -- Allow 1 cent tolerance
