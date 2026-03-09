{% macro generate_dynamic_pivot(table, row_col, pivot_col, value_col, agg_function='SUM') %}

  {#
    Generate a dynamic pivot query based on distinct values in pivot column.
    Useful for creating wide-format reports from narrow data.
    
    Args:
      table: Source table/model reference
      row_col: Column to group by (becomes rows)
      pivot_col: Column whose distinct values become columns
      value_col: Column whose values fill the pivoted cells
      agg_function: Aggregation function (SUM, AVG, COUNT, etc.)
    
    Returns: SQL string with dynamic CASE statements for pivot
    
    Usage:
      {{ generate_dynamic_pivot(
          ref('fct_sales'), 
          'product_category', 
          'fiscal_quarter', 
          'revenue',
          'SUM'
      ) }}
  #}
  
  {%- set query -%}
    SELECT DISTINCT {{ pivot_col }}
    FROM {{ table }}
    WHERE {{ pivot_col }} IS NOT NULL
    ORDER BY {{ pivot_col }}
  {%- endset -%}
  
  {% set results = run_query(query) %}
  
  {% if execute %}
    {% set pivot_values = results.columns[0].values() %}
    
    SELECT
      {{ row_col }},
      {% for pivot_value in pivot_values %}
        {{ agg_function }}(
          CASE WHEN {{ pivot_col }} = '{{ pivot_value }}' 
               THEN {{ value_col }} 
               ELSE 0 
          END
        ) as {{ pivot_value | replace(' ', '_') | replace('-', '_') | lower }}
        {%- if not loop.last -%},{%- endif -%}
      {% endfor %}
    FROM {{ table }}
    GROUP BY {{ row_col }}
    
  {% endif %}

{% endmacro %}
