{#- The columns of a landed source, in a fixed order, read from the parquet files at run time.
    Bronze models select each landed column under its normalised name so the model's columns are
    exactly the union of the source's file headers (union_by_name) plus the landing metadata.
    At parse time (no execute) an empty list is returned; the model then compiles to `select *`,
    which is enough for `dbt parse` and for docs generation on a built warehouse. -#}
{% macro landed_columns(source_name, table_name) %}
    {% if not execute %}
        {{ return([]) }}
    {% endif %}
    {% set sql %}
        select column_name
        from (describe select * from {{ source(source_name, table_name) }})
    {% endset %}
    {% set result = run_query(sql) %}
    {{ return(result.columns[0].values() | list) }}
{% endmacro %}

{#- One bronze model body: every landed column, normalised names, metadata last. -#}
{% macro bronze_select(source_name, table_name, family_columns=[]) %}
    {%- set manifest = source(source_name, 'manifest') -%}
    {%- if execute and not has_active_landing(manifest, table_name) -%}
        {%- set columns = [] -%}
        {%- for name in model.columns -%}
            {%- do columns.append([name, 'varchar']) -%}
        {%- endfor -%}
        {{ return(empty_typed_relation(columns)) }}
    {%- endif -%}
    {%- set cols = landed_columns(source_name, table_name) -%}
    {%- if cols | length == 0 -%}
select * from {{ source(source_name, table_name) }}
    {%- else -%}
select
    {%- for col in cols if not col.startswith('_') %}
    "{{ col }}" as {{ normalize_column_name(col) }},
    {%- endfor %}
    {%- for name in family_columns if name not in cols | map('lower') | list %}
    cast(null as varchar) as {{ name }},
    {%- endfor %}
    _source,
    _file_name,
    _retrieved_at,
    _row_hash
from {{ source(source_name, table_name) }}
    {%- endif -%}
{% endmacro %}

{# A missing download must never masquerade as a source retirement. Compare
   basenames so a copied fixture can be used under a different landed_dir. #}
{% macro has_active_landing(manifest, table_name) %}
    {% set sql %}
        with entries as (
            select unnest(map_entries(coalesce(files, error('Missing manifest files map')))) as f
            from {{ manifest }}
        ),

        expected as (
            select parse_filename(f.value.landed_path) as name
            from entries
            where f.value.source = '{{ table_name }}'
                and not contains(f.value.landed_path, '/_quarantined/')
        ),

        actual as (
            select parse_filename(file) as name
            from glob('{{ var("landed_dir") }}/{{ table_name }}/*.parquet')
        )

        select
            count(*) as files,
            count(*) filter (where e.name is null or a.name is null) as mismatches
        from expected as e
        full outer join actual as a on e.name = a.name
    {% endset %}
    {% set counts = run_query(sql).rows[0] %}
    {% if counts[1] %}
        {{ exceptions.raise_compiler_error('Manifest/parquet mismatch for ' ~ table_name ~
            '. Reconcile the active landing before replacing sessions.') }}
    {% endif %}
    {{ return(counts[0] > 0) }}
{% endmacro %}
