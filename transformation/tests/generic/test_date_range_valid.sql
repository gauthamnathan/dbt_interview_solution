{% test date_range_valid(model, start_date_column, end_date_column, allow_null=False) %}

{#
    Custom generic test to validate that end_date >= start_date.
    
    Usage in schema.yml:
        tests:
          - date_range_valid:
              start_date_column: campaign_start_date
              end_date_column: campaign_end_date
    
    Or allowing null end dates (for ongoing events):
        tests:
          - date_range_valid:
              start_date_column: case_opened_date
              end_date_column: case_closed_date
              allow_null: true
#}

select
    {{ start_date_column }} as start_date,
    {{ end_date_column }} as end_date,
    datediff('day', {{ start_date_column }}, {{ end_date_column }}) as duration_days,
    'End date cannot be before start date' as error_message
from {{ model }}
where {{ end_date_column }} < {{ start_date_column }}
{% if not allow_null %}
   or {{ start_date_column }} is null
   or {{ end_date_column }} is null
{% endif %}

{% endtest %}
