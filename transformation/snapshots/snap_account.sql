{% snapshot snap_account %}

{{
    config(
        target_schema='snapshots',
        unique_key='account_id',
        strategy='timestamp',
        updated_at='systemmodstamp',
        invalidate_hard_deletes=True
    )
}}

select
    account_id,
    name,
    type,
    industry,
    annualrevenue,
    numberofemployees,
    rating,
    ownerid,
    systemmodstamp
from {{ ref('stg_salesforce__account') }}

{% endsnapshot %}
