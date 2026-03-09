-- Singular test to validate opportunity stage history has proper sequencing
-- Ensures no gaps or duplicates in stage progression

with stage_sequences as (
    select
        opportunity_id,
        stage_sequence_number,
        lag(stage_sequence_number) over (partition by opportunity_id order by stage_sequence_number) as prev_sequence,
        count(*) over (partition by opportunity_id, stage_sequence_number) as sequence_count
    from {{ ref('fct_opportunity_stage_history') }}
)

select
    opportunity_id,
    stage_sequence_number,
    prev_sequence,
    sequence_count,
    case
        when sequence_count > 1 then 'Duplicate sequence number'
        when prev_sequence is not null and stage_sequence_number - prev_sequence != 1 
        then 'Gap in sequence'
        else 'Unknown error'
    end as error_reason
from stage_sequences
where 
    -- Duplicate sequence numbers
    sequence_count > 1
    or
    -- Gaps in sequence (should increment by 1)
    (prev_sequence is not null and stage_sequence_number - prev_sequence != 1)
