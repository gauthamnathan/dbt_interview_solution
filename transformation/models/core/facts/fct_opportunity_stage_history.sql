{{
    config(
        materialized='table',
        tags=['fact', 'sales', 'history']
    )
}}

with stage_transitions as (
    select * from {{ ref('int_opportunity_stage_transitions') }}
),

dim_account as (
    select account_key, account_id from {{ ref('dim_account') }}
),

dim_user as (
    select user_key, user_id from {{ ref('dim_user') }}
),

opportunities as (
    select 
        opportunity_id,
        accountid,
        ownerid,
        name as opportunity_name
    from {{ ref('stg_salesforce__opportunity') }}
    where not isdeleted
),

final as (
    select
        -- Surrogate key
        {{ dbt_utils.generate_surrogate_key([
            'st.opportunity_history_id'
        ]) }} as opportunity_stage_history_key,
        
        -- Foreign keys
        {{ dbt_utils.generate_surrogate_key([
            'st.opportunityid'
        ]) }} as opportunity_key,
        coalesce(a.account_key, '-1') as account_key,
        coalesce(u.user_key, '-1') as user_key,
        
        -- Date keys
        cast(st.stage_entry_date as date) as stage_entry_date,
        cast(st.stage_exit_date as date) as stage_exit_date,
        
        -- Degenerate dimensions
        st.opportunityid as opportunity_id,
        st.opportunity_history_id,
        o.opportunity_name,
        
        -- Stage attributes
        st.current_stage,
        st.previous_stage,
        st.next_stage_name,
        st.stage_sequence_number,
        st.stage_progression_type,
        st.stage_velocity_category,
        
        -- Time measures
        st.days_in_stage,
        st.hours_in_stage,
        
        -- Opportunity metrics at stage entry
        coalesce(st.stage_entry_amount, 0) as stage_entry_amount,
        st.stage_entry_probability,
        st.forecastcategory as forecast_category,
        
        -- Flags
        st.is_current_stage,
        st.is_stage_change,
        
        -- Timestamps for detailed analysis
        st.stage_entry_date as stage_entry_timestamp,
        st.stage_exit_date as stage_exit_timestamp
        
    from stage_transitions st
    left join opportunities o
        on st.opportunityid = o.opportunity_id
    left join dim_account a
        on o.accountid = a.account_id
    left join dim_user u
        on o.ownerid = u.user_id
)

select * from final
