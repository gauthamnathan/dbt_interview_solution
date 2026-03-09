{% macro grant_select_on_schemas(schemas, role='reporting_role') %}
  
  {#
    Grant SELECT permissions on all tables in specified schemas.
    Useful for post-hooks to ensure downstream users have access.
    
    Usage:
      {{ grant_select_on_schemas(['core', 'metrics'], 'bi_team_role') }}
  #}
  
  {% if target.name == 'prod' %}
    {% for schema in schemas %}
      {% set grant_sql %}
        -- Grant SELECT on all existing tables in {{ schema }}
        GRANT SELECT ON ALL TABLES IN SCHEMA {{ schema }} TO {{ role }};
        
        -- Grant SELECT on future tables in {{ schema }}
        ALTER DEFAULT PRIVILEGES IN SCHEMA {{ schema }} GRANT SELECT ON TABLES TO {{ role }};
      {% endset %}
      
      {{ log("Granting SELECT on schema " ~ schema ~ " to " ~ role, info=True) }}
      {% do run_query(grant_sql) %}
    {% endfor %}
  {% else %}
    {{ log("Skipping grants in non-prod environment: " ~ target.name, info=True) }}
  {% endif %}

{% endmacro %}
