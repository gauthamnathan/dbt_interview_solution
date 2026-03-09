{% snapshot snap_user %}

{{
    config(
        target_schema='snapshots',
        unique_key='user_id',
        strategy='timestamp',
        updated_at='systemmodstamp',
        invalidate_hard_deletes=True,
        tags=['snapshot', 'sales', 'hr']
    )
}}

{#
    SCD Type 2 snapshot for user/sales rep dimension.
    Tracks changes in user attributes over time including:
    - Role changes (promotions, transfers)
    - Manager changes (reporting structure)
    - Active status changes
    - Team assignments
    
    Use cases:
    - Sales territory analysis over time
    - Career progression tracking
    - Historical quota assignment
    - Manager effectiveness analysis
#}

select
    user_id,
    username,
    concat(firstname, ' ', lastname) as name,
    email,
    userroleid,
    managerid,
    isactive,
    title,
    department,
    employeenumber,
    systemmodstamp
from {{ ref('stg_salesforce__user') }}

{% endsnapshot %}
