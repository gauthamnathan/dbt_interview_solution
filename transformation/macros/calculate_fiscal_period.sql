{% macro calculate_fiscal_year(date_column, fiscal_start_month=4) %}
    case
        when extract(month from {{ date_column }}) >= {{ fiscal_start_month }}
        then extract(year from {{ date_column }})
        else extract(year from {{ date_column }}) - 1
    end
{% endmacro %}

{% macro calculate_fiscal_quarter(date_column, fiscal_start_month=4) %}
    case
        when extract(month from {{ date_column }}) >= {{ fiscal_start_month }}
            and extract(month from {{ date_column }}) < {{ fiscal_start_month + 3 }}
        then 1
        when extract(month from {{ date_column }}) >= {{ fiscal_start_month + 3 }}
            and extract(month from {{ date_column }}) < {{ fiscal_start_month + 6 }}
        then 2
        when extract(month from {{ date_column }}) >= {{ fiscal_start_month + 6 }}
            and extract(month from {{ date_column }}) < {{ fiscal_start_month + 9 }}
        then 3
        else 4
    end
{% endmacro %}
