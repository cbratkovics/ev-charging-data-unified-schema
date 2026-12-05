# ADR-0017 | Incremental replacement when a source has no accepted sessions

This amends the change detection and replacement rules in [ADR-0011](0011-gold-design-amendments.md).

## Failure

A delivery can pass the file contract and still lose every session to row-level
quarantine. A file can also move to batch quarantine or be retired from the landing.
In each case the affected source can have no new fact rows. The default dbt
`delete+insert` strategy only deletes keys present in its staging table, so the old
sessions could continue contributing energy and capacity to monthly reporting.

## Decision

- The active manifest and the top-level Parquet files for each source must agree
  by filename. A mismatch blocks bronze before the fact changes. When both sets
  are empty, bronze uses its documented string columns to produce an empty table.
  The ingestion policy still retains the last good landing on empty or unreadable
  downloads. A failed fetch or an omitted raw file alone never retires data.
- Compare the file names, hashes and accepted counts from silver and the manifest
  with those on the fact in both directions. Only files contributing accepted
  sessions participate. This avoids rewriting a source every time an unchanged
  file has no surviving rows. Replace each changed, populated source as a unit.
- The post-hook removes sources absent from accepted silver before DuckDB commits
  the fact. It runs in the model transaction. Downstream models rebuild separately.
  Run the complete dbt build so bronze, silver and the manifest reflect the same
  landing. A change to transformation logic with unchanged inputs requires a full refresh.
- Scalar bronze and silver row counts compare correctly even when both are empty.
  A separate full outer join checks session keys, source files and row hashes in
  both directions between accepted silver and gold.
- Partial file retirement can leave days with equal capacity. The utilization
  check compares each source to a capacity-weighted mean and uses a fixed
  unequal-capacity example to distinguish the formulas on every build.

## Verification

Run `python -m pytest tests/test_dbt_gold.py`. The fixture covers corrected and
removed sessions, all rows rejected, unchanged reruns, recovery, complete source
removal, a quarantined file, partial removal from a multi-file source and a
manifest mismatch. Compare sorted current gold content through the monthly mart.
The historical station snapshot retains its existing hard-delete policy and is
excluded from comparisons between different histories.
