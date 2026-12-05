-- A source missing on either side must be visible even when its count falls to zero.
-- The fact primary key and silver uniqueness tests enforce one row per session.
select
    coalesce(s.source, g.source) as source,
    coalesce(s.session_sk, g.session_sk) as session_sk
from {{ ref('slv_sessions_unioned') }} as s
full outer join {{ ref('fct_charging_session') }} as g
    on s.source = g.source and s.session_sk = g.session_sk
where
    s.session_sk is null or g.session_sk is null
    or s._row_hash is distinct from g._row_hash
    or s.source_file is distinct from g.source_file
