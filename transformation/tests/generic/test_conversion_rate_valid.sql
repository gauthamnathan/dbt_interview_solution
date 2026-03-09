{% test conversion_rate_valid(model, column_name, min_value=0, max_value=1) %}

{#
    Custom generic test to validate conversion rate/percentage columns are within valid range.
    
    Usage in schema.yml:
        - name: win_rate
          tests:
            - conversion_rate_valid
    
    Or with custom range:
        - name: quota_attainment_pct
          tests:
            - conversion_rate_valid:
                min_value: 0
                max_value: 2  # Allow up to 200%
#}

select
    {{ column_name }},
    {{ min_value }} as expected_min,
    {{ max_value }} as expected_max,
    case
        when {{ column_name }} < {{ min_value }} then 'Value below minimum'
        when {{ column_name }} > {{ max_value }} then 'Value above maximum'
        else 'Value out of range'
    end as error_message
from {{ model }}
where {{ column_name }} < {{ min_value }}
   or {{ column_name }} > {{ max_value }}
   or {{ column_name }} is null

{% endtest %}
