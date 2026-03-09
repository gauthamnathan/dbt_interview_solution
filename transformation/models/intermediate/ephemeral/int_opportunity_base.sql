{{
    config(
        materialized='ephemeral',
        tags=['ephemeral', 'helper']
    )
}}

{#
    Ephemeral model providing base opportunity data with common filters.
    
    This exists only as a CTE in dependent models, avoiding table materialization
    while providing reusable base logic for multiple downstream models.
    
    Used by:
    - int_monthly_metrics_base
#}

select
    id as opportunity_id,
    accountid,
    ownerid,
    campaignid,
    name as opportunity_name,
    
    -- Core attributes
    stagename,
    forecastcategory,
    type,
    leadsource,
    
    -- Monetary
    amount,
    probability,
    expectedrevenue,
    
    -- Dates
    createddate,
    closedate,
    lastmodifieddate,
    
    -- Flags
    isclosed,
    iswon,
    
    -- Metadata
    createdbyid,
    lastmodifiedbyid,
    systemmodstamp

from {{ source('salesforce', 'opportunity') }}
where not isdeleted  -- Standard filter: exclude deleted records
