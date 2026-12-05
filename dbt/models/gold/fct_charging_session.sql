-- Incremental replacement at source grain (ADR-0017). Only files contributing
-- accepted sessions belong in the comparison. Empty sources have no insert key
-- and are removed by the transactional post-hook.
{{
    config(
        materialized='incremental',
        incremental_strategy='delete+insert',
        unique_key='source',
        post_hook="{{ prune_empty_session_sources() }}",
        on_schema_change='fail'
    )
}}

with files as (
    select
        source,
        file_name,
        sha256
    from {{ ref('meta_landed_files') }}
),

accepted as (
    select
        s.*,
        f.sha256 as source_file_sha256
    from {{ ref('slv_sessions_unioned') }} as s
    left join files as f
        on s.source = f.source and s.source_file = f.file_name
),

{% if is_incremental() %}
incoming as (
    select
        source,
        source_file,
        source_file_sha256,
        count(*) as sessions
    from accepted
    group by source, source_file, source_file_sha256
),

loaded as (
    select
        source,
        source_file,
        source_file_sha256,
        count(*) as sessions
    from {{ this }}
    group by source, source_file, source_file_sha256
),

changed as (
    select distinct coalesce(i.source, l.source) as source
    from incoming as i
    full outer join loaded as l
        on
            i.source = l.source
            and i.source_file = l.source_file
            and i.source_file_sha256 = l.source_file_sha256
    where i.sessions is distinct from l.sessions
),
{% endif %}

sessions as (
    select * from accepted
    {% if is_incremental() %}
    where source in (select changed.source from changed)
    {% endif %}
)

select
    session_sk,
    source,
    source_family,
    source_session_id,
    source_file,
    source_file_sha256,
    cast(source_delivery_block as integer) as source_delivery_block,
    case when source = 'dft_2017' then 'dft_2017/' || coalesce(site_key, '<null>') else source end
        as operator_key,
    station_key,
    station_name_raw,
    site_key,
    port_id,
    port_id_present,
    start_utc,
    end_utc,
    start_local,
    end_local,
    start_tz,
    is_dst_ambiguous,
    energy_kwh,
    charging_minutes,
    connected_minutes,
    connected_minutes_reported,
    duration_disagreement_minutes,
    idle_minutes,
    duration_availability,
    publisher_excluded_rule,
    implied_kw,
    timestamp_precision_seconds,
    is_non_trivial,
    list_aggregate(quality_flags, 'string_agg', ',') as quality_flags,
    natural_key_hash,
    _row_hash
from sessions
