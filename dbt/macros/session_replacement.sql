{# delete+insert only receives sources with rows. Retire the remaining partitions
   in the same DuckDB transaction, after a successful insert and before commit. #}
{% macro prune_empty_session_sources() %}
    {% if is_incremental() %}
        delete from {{ this }} as prior
        where not exists (
            select 1 from {{ ref('slv_sessions_unioned') }} as accepted
            where accepted.source = prior.source
        )
    {% endif %}
{% endmacro %}
