{{
    config(
        materialized='incremental',
        unique_key='lead_key',
        tags=['fact', 'sales', 'incremental']
    )
}}

with leads as (
    select * from {{ ref('stg_salesforce__lead') }}
    where not isdeleted
    
    {% if is_incremental() %}
        and lastmodifieddate > (select max(last_modified_date) from {{ this }})
    {% endif %}
),

dim_user as (
    select user_key, user_id from {{ ref('dim_user') }}
),

final as (
    select
        -- Surrogate key
        {{ dbt_utils.generate_surrogate_key(['l.lead_id']) }} as lead_key,
        
        -- Foreign keys
        coalesce(u.user_key, '-1') as owner_key,
        '-1' as campaign_key,
        
        -- Date keys
        cast(l.createddate as date) as created_date,
        cast(l.converteddate as date) as converted_date,
        
        -- Degenerate dimensions
        l.lead_id,
        concat(l.firstname, ' ', l.lastname) as lead_name,
        l.company,
        l.title,
        l.status,
        l.industry,
        l.rating,
        l.leadsource as lead_source,
        
        -- Measures
        datediff('day', l.createddate, coalesce(cast(l.converteddate as date), current_date)) as days_to_conversion,
        
        -- Flags
        l.isconverted as is_converted,
        l.isunreadbyowner as is_unread,
        
        -- Metadata for incremental logic
        l.lastmodifieddate as last_modified_date
        
    from leads l
    left join dim_user u
        on l.ownerid = u.user_id
)

select * from final
