{{
    config(
        materialized='table',
        tags=['intermediate', 'sales', 'history']
    )
}}

with opportunity_history as (
    select * from {{ ref('stg_salesforce__opportunity_history') }}
    where not isdeleted
),

-- Get the next stage change for calculating duration
stage_changes_with_next as (
    select
        opportunity_history_id,
        opportunityid,
        stagename,
        amount,
        probability,
        closedate,
        createddate as stage_entry_date,
        
        -- Get the next stage entry date using window function
        lead(createddate) over (
            partition by opportunityid 
            order by createddate
        ) as stage_exit_date,
        
        -- Calculate stage sequence
        row_number() over (
            partition by opportunityid 
            order by createddate
        ) as stage_sequence,
        
        -- Previous stage for tracking progression
        lag(stagename) over (
            partition by opportunityid 
            order by createddate
        ) as previous_stage,
        
        -- Track amount changes
        lag(amount) over (
            partition by opportunityid 
            order by createddate
        ) as previous_amount,
        
        createdbyid,
        systemmodstamp
        
    from opportunity_history
),

enriched as (
    select
        *,
        
        -- Calculate days in stage
        case
            when stage_exit_date is not null 
            then {{ dbt.datediff('stage_entry_date', 'stage_exit_date', 'day') }}
            else {{ dbt.datediff('stage_entry_date', 'current_date', 'day') }}
        end as days_in_stage,
        
        -- Is this the current stage?
        case when stage_exit_date is null then true else false end as is_current_stage,
        
        -- Amount change from previous stage
        coalesce(amount, 0) - coalesce(previous_amount, 0) as amount_change,
        
        -- Stage movement direction
        case
            when previous_stage is null then 'Initial'
            when stagename != previous_stage then 'Forward'
            else 'Updated'
        end as stage_movement
        
    from stage_changes_with_next
)

select * from enriched
