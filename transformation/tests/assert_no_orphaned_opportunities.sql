-- Singular test to ensure all opportunities have valid account references
-- Orphaned opportunities indicate data quality issues

select
    o.opportunity_id,
    o.account_key,
    o.opportunity_name,
    o.amount,
    'Orphaned opportunity - account does not exist in dim_account' as error_message
from {{ ref('fct_opportunity') }} o
left join {{ ref('dim_account') }} a
    on o.account_key = a.account_key
where a.account_key is null
    and o.account_key != '-1'  -- Exclude default unknown key
