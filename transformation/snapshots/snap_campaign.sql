{% snapshot snap_campaign %}

{{
    config(
        target_schema='snapshots',
        unique_key='campaign_id',
        strategy='timestamp',
        updated_at='systemmodstamp',
        invalidate_hard_deletes=True,
        tags=['snapshot', 'marketing']
    )
}}

{#
    SCD Type 2 snapshot for campaign dimension.
    Tracks changes in campaign attributes over time including:
    - Name changes
    - Status updates
    - Budget modifications
    - Start/end date adjustments
    
    Use cases:
    - Historical campaign performance analysis
    - Budget trend tracking
    - Campaign lifecycle analysis
#}

select
    campaign_id,
    name as campaign_name,
    type as campaign_type,
    status,
    startdate,
    enddate,
    expectedrevenue,
    budgetedcost,
    actualcost,
    expectedresponse,
    numbersent,
    isactive,
    systemmodstamp
from {{ ref('stg_salesforce__campaign') }}

{% endsnapshot %}
