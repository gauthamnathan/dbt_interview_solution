{% test sequence_continuous(model, column_name, partition_by) %}

{#
    Custom generic test to validate that sequence numbers are continuous (no gaps).
    Useful for validating history tables with stage_sequence, status_sequence, etc.
    
    Usage in schema.yml:
        tests:
          - sequence_continuous:
              column_name: stage_sequence
              partition_by: opportunity_id
#}

with sequence_check as (
    select
        {{ partition_by }},
        {{ column_name }},
        lag({{ column_name }}) over (
            partition by {{ partition_by }} 
            order by {{ column_name }}
        ) as previous_sequence
    from {{ model }}
)

select
    {{ partition_by }},
    {{ column_name }},
    previous_sequence,
    {{ column_name }} - previous_sequence as gap_size,
    'Gap in sequence detected' as error_message
from sequence_check  
where previous_sequence is not null
  and {{ column_name }} - previous_sequence != 1

{% endtest %}
