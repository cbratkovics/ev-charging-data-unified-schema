-- Equal capacity on every surviving day makes both formulas identical. Check
-- actual data against a capacity-weighted mean, and keep a fixed unequal-weight
-- example that catches accidental averaging even after a source disappears.
with daily as (
    select
        source,
        connected_minutes,
        available_port_minutes
    from {{ ref('fct_station_day') }}
    where not is_excluded_day and available_port_minutes > 0 and connected_minutes is not null
    union all
    select
        '__unequal_weights__' as source,
        30 as connected_minutes,
        60 as available_port_minutes
    union all
    select
        '__unequal_weights__' as source,
        0 as connected_minutes,
        180 as available_port_minutes
),

per_source as (
    select
        source,
        {{ utilization_ratio('connected_minutes', 'available_port_minutes') }} as ratio_of_sums,
        sum((connected_minutes / available_port_minutes) * available_port_minutes)
        / sum(available_port_minutes) as weighted_mean,
        avg(connected_minutes / available_port_minutes) as mean_of_daily_ratios
    from daily
    group by source
)

select *
from per_source
where
    ratio_of_sums is null
    or abs(ratio_of_sums - weighted_mean) > 1e-9
    or (
        source = '__unequal_weights__'
        and (
            abs(ratio_of_sums - 0.125) > 1e-9
            or abs(ratio_of_sums - mean_of_daily_ratios) < 1e-9
        )
    )
