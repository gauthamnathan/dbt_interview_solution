{{
    config(
        materialized='table',
        tags=['dimension', 'marketing']
    )
}}

with campaigns as (
    select * from {{ ref('stg_salesforce__campaign') }}
),

enhanced_campaigns as (
    select        
        {{ dbt_utils.generate_surrogate_key(['campaign_id']) }} as campaign_key, -- Surrogate key
        campaign_id, -- Natural key
        -- Attributes
        name as campaign_name,
        type as campaign_type,
        status as campaign_status,
        startdate as start_date,
        enddate as end_date,
        expectedrevenue as expected_revenue,
        budgetedcost as budgeted_cost,
        actualcost as actual_cost,
        numberofleads as number_of_leads,
        numberofconvertedleads as number_of_converted_leads,
        numberofcontacts as number_of_contacts,
        numberofopportunities as number_of_opportunities,
        numberofresponses as number_of_responses,
        amountallopportunities as amount_all_opportunities,
        amountwonopportunities as amount_won_opportunities,
        -- Calculated metrics
        case
            when numberofleads > 0 
            then numberofconvertedleads::float / numberofleads::float
            else 0
        end as conversion_rate,
        case
            when budgetedcost > 0
            then amountwonopportunities::float / budgetedcost::float
            else 0
        end as roi_ratio,
        -- Metadata
        createddate as created_date,
        lastmodifieddate as last_modified_date
    from campaigns
)

select * from enhanced_campaigns
