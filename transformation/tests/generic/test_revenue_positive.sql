{% test revenue_positive(model, column_name) %}

{#
    Custom generic test to validate revenue/monetary columns are non-negative.
    
    Usage in schema.yml:
        - name: total_revenue
          tests:
            - revenue_positive
    
    Or with custom error message:
        - name: amount
          tests:
            - revenue_positive:
                config:
                  severity: error
                  error_if: ">= 1"
#}

select
    {{ column_name }},
    'Revenue cannot be negative' as error_message
from {{ model }}
where {{ column_name }} < 0

{% endtest %}
