{{
    config(
        materialized='ephemeral',
        tags=['ephemeral', 'helper']
    )
}}

{#
    Ephemeral model providing base case data with common filters.
    
    Provides clean, filtered case data as a CTE for downstream models,
    avoiding redundant filtering logic and table materialization.
    
    Used by:
    - int_monthly_metrics_base
#}

select
    id as case_id,
    casenumber,
    accountid,
    contactid,
    ownerid,
    
    -- Core attributes
    subject,
    description,
    status,
    priority,
    type,
    reason,
    origin,
    
    -- Dates
    createddate,
    closeddate,
    lastmodifieddate,
    
    -- Flags
    isclosed,
    isescalated,
    
    -- Metadata
    createdbyid,
    lastmodifiedbyid,
    systemmodstamp

from {{ source('salesforce', 'case') }}
where not isdeleted  -- Standard filter: exclude deleted records
