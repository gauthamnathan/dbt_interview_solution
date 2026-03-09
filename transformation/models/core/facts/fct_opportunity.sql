{{
    config(
        materialized='table',
        tags=['fact', 'sales'],
        pre_hook=[
            "{{ log('Building fct_opportunity with ' ~ var('lookback_days', 90) ~ ' day lookback', info=True) }}"
        ],
        post_hook=[
            "{{ log_model_run_stats() }}",
            "{% if target.name == 'prod' %}ANALYZE {{ this }}{% endif %}"
        ]
    )
}}

with opportunities as (
    select * from {{ ref('int_opportunities_enriched') }}
),

dim_account as (
    select account_key, account_id from {{ ref('dim_account') }}
),

dim_user as (
    select user_key, user_id from {{ ref('dim_user') }}
),

dim_campaign as (
    select campaign_key, campaign_id from {{ ref('dim_campaign') }}
),

final as (
    select
        -- Surrogate key for the fact
        {{ dbt_utils.generate_surrogate_key(['o.opportunity_id']) }} as opportunity_key,
        
        -- Foreign keys to dimensions
        coalesce(a.account_key, '-1') as account_key,
        coalesce(u.user_key, '-1') as owner_key,
        coalesce(c.campaign_key, '-1') as campaign_key,
        
        -- Date keys
        cast(o.createddate as date) as created_date,
        cast(o.closedate as date) as close_date,
        cast(o.laststagechangedate as date) as last_stage_change_date,
        
        -- Degenerate dimensions (high-cardinality descriptors)
        o.opportunity_id,
        o.name as opportunity_name,
        o.stagename as stage_name,
        o.type as opportunity_type,
        o.leadsource as lead_source,
        o.forecastcategory as forecast_category,
        
        -- Measures (additive)
        coalesce(o.amount, 0) as amount,
        coalesce(o.expectedrevenue, 0) as expected_revenue,
        coalesce(o.probability, 0) as probability,
        coalesce(cast(o.totalopportunityquantity as decimal), 0) as quantity,
        
        -- Measures (non-additive or semi-additive)
        o.days_to_close,
        o.days_since_created,
        
        -- Flags (for filtering/segmentation)
        o.isclosed as is_closed,
        o.iswon as is_won,
        o.is_stale,
        
        -- Pre-aggregated facts
        o.account_opportunity_sequence,
        o.owner_annual_pipeline,
        
        -- Status groupings
        o.opportunity_status_group,
        o.opportunity_age_bucket
        
    from opportunities o
    left join dim_account a
        on o.accountid = a.account_id
    left join dim_user u
        on o.ownerid = u.user_id
    left join dim_campaign c
        on o.campaignid = c.campaign_id
)

select * from final
