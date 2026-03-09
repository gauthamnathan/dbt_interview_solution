{% docs fct_overview %}
Fact tables contain measurable, quantitative data about business events. Each row represents a specific business event or transaction and is connected to dimension tables via foreign keys.
{% enddocs %}

{% docs fct_grain_concept %}
The grain defines the level of detail captured in this fact table. Each row represents exactly one instance at the stated grain. Queries should always be written with this grain in mind to avoid double-counting.
{% enddocs %}

{% docs fct_additive_measures %}
Measures in this table are fully additive — they can be summed across any dimension without producing misleading results.
{% enddocs %}

{% docs fct_history_pattern %}
This table follows a history pattern, capturing point-in-time snapshots of records as they change over time. Use the effective date fields to filter to the desired snapshot date.
{% enddocs %}

{% docs fct_foreign_key_pattern %}
Foreign keys in this table reference the surrogate keys of their respective dimension tables. A default unknown key is used when the source value is null or unresolvable.
{% enddocs %}

{% docs default_key_handling %}
When a foreign key value is null or cannot be resolved to a dimension record, a default sentinel key (e.g. `-1` or `'UNKNOWN'`) is substituted to maintain referential integrity.
{% enddocs %}

{% docs surrogate_key_strategy %}
Surrogate keys are generated using `dbt_utils.generate_surrogate_key()` from a stable combination of natural key columns. They are deterministic and will produce the same value given the same inputs.
{% enddocs %}

{% docs incremental_strategy %}
This model uses an incremental materialization strategy. On full-refresh runs all data is rebuilt from scratch. On incremental runs only new or updated records since the last run are processed, based on the watermark column.
{% enddocs %}

{% docs dim_overview %}
Dimension tables provide descriptive context for the measures stored in fact tables. Each row represents a unique entity and is identified by a surrogate key.
{% enddocs %}

{% docs dim_grain_concept %}
Each row in this dimension table represents a unique entity at the stated grain. Surrogate keys are used to join to fact tables.
{% enddocs %}

{% docs dim_date_usage %}
This date dimension table contains one row per calendar date and provides date attributes (day, week, month, quarter, fiscal year, etc.) used for time-based analysis. Join fact tables to this dimension on any date foreign key.
{% enddocs %}

{% docs fiscal_year_logic %}
Fiscal year calculations are based on the company's fiscal calendar. The fiscal year starts in February (month 2), so a date in January belongs to the previous fiscal year.
{% enddocs %}
