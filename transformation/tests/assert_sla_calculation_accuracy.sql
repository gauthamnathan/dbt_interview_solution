-- Singular test to validate SLA status calculation logic
-- Ensures SLA thresholds are correctly applied based on priority

select
    case_id,
    priority,
    hours_to_resolution,
    sla_status,
    case
        when priority in ('Critical', 'High') and hours_to_resolution > 48
        then 'Should be Missed SLA but is Met SLA'
        when priority in ('Medium', 'Low') and hours_to_resolution > 120
        then 'Should be Missed SLA but is Met SLA'
        else 'Logic error in SLA status'
    end as error_reason
from {{ ref('fct_case') }}
where (
    -- High priority cases over 48 hours should NOT have "Met SLA"
    (priority in ('Critical', 'High') 
        and hours_to_resolution > 48 
        and sla_status = 'Met SLA')
    or
    -- Medium/Low priority cases over 120 hours should NOT have "Met SLA"
    (priority in ('Medium', 'Low') 
        and hours_to_resolution > 120 
        and sla_status = 'Met SLA')
)
