{% macro get_incremental_window(date_column='created_date', lookback_days=None) %}

  {#
    Generate WHERE clause for incremental models with configurable lookback.
    Handles both initial load and incremental updates.
    
    Args:
      date_column: Name of the date column to filter on
      lookback_days: Number of days to look back (defaults to var('lookback_days'))
    
    Returns: String containing WHERE clause for incremental logic
    
    Usage in model:
      {{ config(materialized='incremental', unique_key='id') }}
      
      SELECT * FROM source_table
      {{ get_incremental_window('updated_at', 7) }}
  #}
  
  {% set lookback = lookback_days or var('lookback_days', 90) %}
  
  {% if is_incremental() %}
    WHERE {{ date_column }} >= (
      SELECT COALESCE(MAX({{ date_column }}), CURRENT_DATE - INTERVAL '{{ lookback }}' DAY)
      FROM {{ this }}
    ) - INTERVAL '{{ lookback }}' DAY
  {% endif %}

{% endmacro %}
