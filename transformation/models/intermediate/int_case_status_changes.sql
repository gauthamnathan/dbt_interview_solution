{{
    config(
        materialized='table',
        tags=['intermediate', 'support', 'history']
    )
}}

with case_history as (
    select * from {{ ref('stg_salesforce__case_history_2') }}
    where not isdeleted
),

-- Get status changes with timing
status_changes_with_next as (
    select
        case_history_id,
        caseid,
        ownerid,
        status,
        lastmodifieddate as status_entry_date,
        
        -- Get next status change date
        lead(lastmodifieddate) over (
            partition by caseid 
            order by lastmodifieddate
        ) as status_exit_date,
        
        -- Status sequence
        row_number() over (
            partition by caseid 
            order by lastmodifieddate
        ) as status_sequence,
        
        -- Previous status
        lag(status) over (
            partition by caseid 
            order by lastmodifieddate
        ) as previous_status,
        
        -- Owner changes
        lag(ownerid) over (
            partition by caseid 
            order by lastmodifieddate
        ) as previous_owner,
        
        lastmodifiedbyid,
        systemmodstamp
        
    from case_history
),

enriched as (
    select
        *,
        
        -- Calculate time in status (in hours for more precision)
        case
            when status_exit_date is not null 
            then {{ dbt.datediff('status_entry_date', 'status_exit_date', 'hour') }}
            else {{ dbt.datediff('status_entry_date', 'current_timestamp', 'hour') }}
        end as hours_in_status,
        
        -- Days in status
        case
            when status_exit_date is not null 
            then {{ dbt.datediff('status_entry_date', 'status_exit_date', 'day') }}
            else {{ dbt.datediff('status_entry_date', 'current_date', 'day') }}
        end as days_in_status,
        
        -- Is this the current status?
        case when status_exit_date is null then true else false end as is_current_status,
        
        -- Did owner change?
        case 
            when ownerid != previous_owner then true 
            else false 
        end as owner_changed,
        
        -- Status change type
        case
            when previous_status is null then 'Initial'
            when status = 'Closed' then 'Resolved'
            when status = 'Escalated' then 'Escalated'
            when previous_status = 'Closed' then 'Reopened'
            else 'In Progress'
        end as status_change_type
        
    from status_changes_with_next
)

select * from enriched
