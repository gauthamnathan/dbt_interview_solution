{{
    config(
        materialized='table',
        tags=['dimension', 'user']
    )
}}

with users as (
    select * from {{ ref('stg_salesforce__user') }}
),

user_roles as (
    select * from {{ ref('stg_salesforce__user_role') }}
),

enriched_users as (
    select        
        {{ dbt_utils.generate_surrogate_key(['u.user_id']) }} as user_key, -- Surrogate key
        u.user_id, -- Natural key
        -- Attributes
        u.username,
        u.email,
        concat(u.firstname, ' ', u.lastname) as user_name,
        u.title,
        u.department,
        u.usertype as user_type,
        u.isactive as is_active,        
        -- Role hierarchy
        u.userroleid as user_role_id,
        r.name as role_name,
        r.rollupdescription as role_code,        
        -- Metadata
        u.createddate as created_date,
        u.lastmodifieddate as last_modified_date        
    from users u
    left join user_roles r
        on u.userroleid = r.user_role_id
)

select * from enriched_users
