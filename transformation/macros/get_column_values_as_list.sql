{% macro get_column_values_as_list(table, column) %}

  {#
    Fetch distinct values from a column and return as a list.
    Useful for dynamic SQL generation and validation.
    
    Returns: List of distinct values
    
    Usage:
      {% set stages = get_column_values_as_list(ref('dim_stage'), 'stage_name') %}
      {% for stage in stages %}
        {{ stage }}
      {% endfor %}
  #}
  
  {% set query %}
    SELECT DISTINCT {{ column }}
    FROM {{ table }}
    WHERE {{ column }} IS NOT NULL
    ORDER BY {{ column }}
  {% endset %}
  
  {% set results = run_query(query) %}
  
  {% if execute %}
    {% set value_list = results.columns[0].values() %}
    {{ return(value_list) }}
  {% else %}
    {{ return([]) }}
  {% endif %}

{% endmacro %}
