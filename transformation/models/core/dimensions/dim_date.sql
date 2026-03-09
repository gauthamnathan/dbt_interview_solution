{{
    config(
        materialized='table',
        tags=['dimension', 'date']
    )
}}

with date_spine as (
    {{ dbt_date.get_date_dimension('2020-01-01', '2030-12-31') }}
),

enhanced as (
    select
        date_day,
        day_of_week_name as day_name,
        day_of_week,
        day_of_month,
        day_of_year,
        week_of_year,
        week_start_date,
        week_end_date,
        month_name,
        month_of_year,
        quarter_of_year,
        year_number,
        day_of_week in (1, 7) as is_weekend,
        -- Custom business flags
        case
            when day_of_week in (1, 7) then false
            else true
        end as is_business_day,
        -- Fiscal year logic (fiscal year starts April 1)
        case
            when month_of_year >= 4 then year_number
            else year_number - 1
        end as fiscal_year,
        case
            when month_of_year in (4, 5, 6) then 1
            when month_of_year in (7, 8, 9) then 2
            when month_of_year in (10, 11, 12) then 3
            else 4
        end as fiscal_quarter
    from date_spine
)

select * from enhanced
