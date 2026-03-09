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

-- Add row numbers to identify stage sequence
stage_sequence as (
    select
        opportunityid,
        opportunity_history_id,
        createddate as stage_entry_date,
        stagename,
        fromopportunitystagename as previous_stage,
        amount,
        probability,
        forecastcategory,
        
        -- Calculate sequence numbers
        row_number() over (
            partition by opportunityid 
            order by createddate
        ) as stage_sequence_number,
        
        -- Get next stage entry date using LEAD
        lead(createddate) over (
            partition by opportunityid 
            order by createddate
        ) as next_stage_entry_date,
        
        -- Get next stage name
        lead(stagename) over (
            partition by opportunityid 
            order by createddate
        ) as next_stage_name
        
    from opportunity_history
),

-- Calculate time in stage
stage_durations as (
    select
        opportunityid,
        opportunity_history_id,
        stage_entry_date,
        stagename as current_stage,
        previous_stage,
        next_stage_name,
        stage_sequence_number,
        
        -- Calculate stage exit date (either next stage entry or current timestamp for active stage)
        coalesce(
            next_stage_entry_date,
            current_timestamp
        ) as stage_exit_date,
        
        -- Calculate days in stage
        datediff('day', 
            stage_entry_date, 
            coalesce(next_stage_entry_date, current_timestamp)
        ) as days_in_stage,
        
        -- Calculate hours for more precision
        datediff('hour', 
            stage_entry_date, 
            coalesce(next_stage_entry_date, current_timestamp)
        ) as hours_in_stage,
        
        -- Metrics at stage entry
        amount as stage_entry_amount,
        probability as stage_entry_probability,
        forecastcategory,
        
        -- Flags
        case when next_stage_entry_date is null then true else false end as is_current_stage,
        case 
            when previous_stage is not null 
            and stagename != previous_stage 
            then true 
            else false 
        end as is_stage_change
        
    from stage_sequence
),

-- Add stage progression indicators
final as (
    select
        *,
        
        -- Stage progression direction
        case
            when current_stage like '%Won%' or current_stage like '%Closed Won%' then 'Won'
            when current_stage like '%Lost%' or current_stage like '%Closed Lost%' then 'Lost'
            when stage_sequence_number = 1 then 'New'
            when next_stage_name is null then 'Current'
            when next_stage_name like '%Won%' then 'Progressing to Win'
            when next_stage_name like '%Lost%' then 'Progressing to Loss'
            else 'Progressing'
        end as stage_progression_type,
        
        -- Stage velocity category
        case
            when days_in_stage <= 7 then 'Fast (<=7 days)'
            when days_in_stage <= 30 then 'Normal (8-30 days)'
            when days_in_stage <= 90 then 'Slow (31-90 days)'
            else 'Very Slow (>90 days)'
        end as stage_velocity_category
        
    from stage_durations
)

select * from final
