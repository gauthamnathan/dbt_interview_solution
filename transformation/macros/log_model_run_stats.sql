{% macro log_model_run_stats() %}

  {#
    Log detailed statistics about the current model run.
    Useful for performance monitoring and debugging.
    
    Usage in model config:
      post_hook: "{{ log_model_run_stats() }}"
  #}
  
  {% if var('enable_performance_logging', true) %}
    {% set query %}
      SELECT 
        '{{ this }}' as model_name,
        COUNT(*) as row_count,
        CURRENT_TIMESTAMP as logged_at,
        '{{ target.name }}' as target_environment,
        '{{ run_started_at }}' as run_started_at
      FROM {{ this }}
    {% endset %}
    
    {% set results = run_query(query) %}
    
    {% if execute %}
      {% set row_count = results.columns[1].values()[0] %}
      {{ log("Model " ~ this ~ " completed with " ~ row_count ~ " rows", info=True) }}
    {% endif %}
  {% endif %}

{% endmacro %}
