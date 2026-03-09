{{
    config(
        materialized='table',
        tags=['fact', 'support', 'history']
    )
}}

with status_transitions as (
    select * from {{ ref('int_case_status_transitions') }}
),

dim_account as (
    select account_key, account_id from {{ ref('dim_account') }}
),

dim_user as (
    select user_key, user_id from {{ ref('dim_user') }}
),

final as (
    select
        -- Surrogate key
        {{ dbt_utils.generate_surrogate_key([
            'st.case_history_id'
        ]) }} as case_status_history_key,
        
        -- Foreign keys
        {{ dbt_utils.generate_surrogate_key([
            'st.caseid'
        ]) }} as case_key,
        coalesce(a.account_key, '-1') as account_key,
        coalesce(u.user_key, '-1') as owner_key,
        
        -- Date keys
        cast(st.status_entry_date as date) as status_entry_date,
        cast(st.status_exit_date as date) as status_exit_date,
        
        -- Degenerate dimensions
        st.caseid as case_id,
        st.case_history_id,
        st.ownerid as owner_id,
        
        -- Status attributes
        st.current_status,
        st.previous_status,
        st.next_status,
        st.status_sequence_number,
        st.status_progression_type,
        st.response_time_category,
        
        -- Case attributes
        st.priority,
        st.case_type,
        st.case_origin,
        st.case_reason,
        
        -- Time measures
        st.days_in_status,
        st.hours_in_status,
        st.minutes_in_status,
        
        -- SLA and performance metrics
        st.sla_status,
        case when st.sla_status = 'SLA Breach' then 1 else 0 end as sla_breach_flag,
        case when st.sla_status = 'Within SLA' then 1 else 0 end as sla_met_flag,
        
        -- Flags
        st.is_current_status,
        st.is_status_change,
        st.has_escalation,
        st.is_reopened,
        st.is_case_closed,
        
        -- Timestamps for detailed analysis
        st.status_entry_date as status_entry_timestamp,
        st.status_exit_date as status_exit_timestamp,
        st.case_closed_date
        
    from status_transitions st
    left join dim_account a
        on st.accountid = a.account_id
    left join dim_user u
        on st.ownerid = u.user_id
)

select * from final
