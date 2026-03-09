{% macro create_audit_columns() %}

  {#
    Generate standard audit columns for tracking data lineage.
    Add to all fact and dimension tables for governance.
    
    Returns: SQL selecting audit metadata columns
    
    Usage:
      SELECT 
        col1,
        col2,
        {{ create_audit_columns() }}
      FROM source
  #}
  
  CURRENT_TIMESTAMP as dbt_loaded_at,
  '{{ run_started_at }}' as dbt_run_started_at,
  '{{ target.name }}' as dbt_target_environment,
  '{{ invocation_id }}' as dbt_invocation_id,
  '{{ dbt_version }}' as dbt_version_used

{% endmacro %}
