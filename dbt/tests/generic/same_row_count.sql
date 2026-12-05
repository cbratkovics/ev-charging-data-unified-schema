{# Scalar counts always produce a row, including when either input is empty.
   A grouped comparison can yield a null failure count or miss one-sided loss. #}
{% test same_row_count(model, compare_model) %}
    with counts as (
        select
            (select count(*) from {{ model }}) as observed_rows,
            (select count(*) from {{ compare_model }}) as expected_rows
    )

    select * from counts
    where observed_rows <> expected_rows
{% endtest %}
