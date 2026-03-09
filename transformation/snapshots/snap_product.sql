{% snapshot snap_product %}

{{
    config(
        target_schema='snapshots',
        unique_key='product_id',
        strategy='check',
        check_cols=['name', 'productcode', 'family', 'isactive'],
        invalidate_hard_deletes=True,
        tags=['snapshot', 'product']
    )
}}

{#
    SCD Type 2 snapshot for product dimension using check strategy.
    Tracks changes in product attributes including:
    - Name/SKU changes
    - Product family reclassifications
    - Active status changes
    
    Note: Uses check strategy instead of timestamp as products may not
    have reliable updated_at fields in all source systems.
    
    Use cases:
    - Product lifecycle analysis
    - Historical pricing correlation
    - Product portfolio evolution
#}

select
    product_id,
    name,
    productcode,
    description,
    family,
    isactive
from {{ ref('stg_salesforce__product_2') }}

{% endsnapshot %}
