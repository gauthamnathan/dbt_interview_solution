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

cases as (
    select * from {{ ref('stg_salesforce__case') }}
    where not isdeleted
),

-- Add sequence and calculate transitions
status_sequence as (
    select
        ch.caseid,
        ch.case_history_id,
        ch.lastmodifieddate as status_change_date,
        ch.status as current_status,
        ch.ownerid,
        
        -- Get previous status using LAG
        lag(ch.status) over (
            partition by ch.caseid 
            order by ch.lastmodifieddate
        ) as previous_status,
        
        -- Calculate sequence numbers
        row_number() over (
            partition by ch.caseid 
            order by ch.lastmodifieddate
        ) as status_sequence_number,
        
        -- Get next status change date using LEAD
        lead(ch.lastmodifieddate) over (
            partition by ch.caseid 
            order by ch.lastmodifieddate
        ) as next_status_change_date,
        
        -- Get next status
        lead(ch.status) over (
            partition by ch.caseid 
            order by ch.lastmodifieddate
        ) as next_status
        
    from case_history ch
),

-- Join with case details and calculate durations
status_durations as (
    select
        ss.caseid,
        ss.case_history_id,
        ss.status_change_date as status_entry_date,
        ss.current_status,
        ss.previous_status,
        ss.next_status,
        ss.status_sequence_number,
        ss.ownerid,
        
        -- Get case attributes
        c.priority,
        c.type as case_type,
        c.origin as case_origin,
        c.reason as case_reason,
        c.accountid,
        c.contactid,
        
        -- Calculate status exit date
        coalesce(
            ss.next_status_change_date,
            current_timestamp
        ) as status_exit_date,
        
        -- Calculate time in status
        datediff('day', 
            ss.status_change_date, 
            coalesce(ss.next_status_change_date, current_timestamp)
        ) as days_in_status,
        
        datediff('hour', 
            ss.status_change_date, 
            coalesce(ss.next_status_change_date, current_timestamp)
        ) as hours_in_status,
        
        datediff('minute', 
            ss.status_change_date, 
            coalesce(ss.next_status_change_date, current_timestamp)
        ) as minutes_in_status,
        
        -- Flags
        case when ss.next_status_change_date is null then true else false end as is_current_status,
        case 
            when ss.previous_status is not null 
            and ss.current_status != ss.previous_status 
            then true 
            else false 
        end as is_status_change,
        
        -- Case resolution info
        c.isclosed as is_case_closed,
        c.closeddate as case_closed_date
        
    from status_sequence ss
    left join cases c
        on ss.caseid = c.case_id
),

-- Add business logic and categorizations
final as (
    select
        *,
        
        -- Status progression type
        case
            when current_status like '%Closed%' or current_status like '%Resolved%' then 'Resolved'
            when current_status like '%Escalated%' then 'Escalated'
            when current_status like '%New%' or status_sequence_number = 1 then 'New'
            when is_current_status then 'Active'
            when next_status like '%Closed%' or next_status like '%Resolved%' then 'Progressing to Resolution'
            else 'In Progress'
        end as status_progression_type,
        
        -- SLA compliance indicators (example: 24 hours for high priority)
        case
            when priority = 'High' and hours_in_status <= 24 then 'Within SLA'
            when priority = 'High' and hours_in_status > 24 then 'SLA Breach'
            when priority = 'Medium' and hours_in_status <= 72 then 'Within SLA'
            when priority = 'Medium' and hours_in_status > 72 then 'SLA Breach'
            when priority = 'Low' and hours_in_status <= 168 then 'Within SLA'
            when priority = 'Low' and hours_in_status > 168 then 'SLA Breach'
            else 'No SLA'
        end as sla_status,
        
        -- Response time category
        case
            when hours_in_status <= 1 then 'Immediate (<1 hour)'
            when hours_in_status <= 24 then 'Fast (1-24 hours)'
            when hours_in_status <= 72 then 'Normal (1-3 days)'
            when hours_in_status <= 168 then 'Slow (3-7 days)'
            else 'Very Slow (>7 days)'
        end as response_time_category,
        
        -- Escalation flag
        case
            when current_status like '%Escalated%' or next_status like '%Escalated%' then true
            else false
        end as has_escalation,
        
        -- Reopened flag (if status goes from closed back to open)
        case
            when previous_status like '%Closed%' 
            and current_status not like '%Closed%' 
            then true
            else false
        end as is_reopened
        
    from status_durations
)

select * from final
