# PostgreSQL Cheat Sheet

SQL patterns for reporting, reconciliation, data quality checks, and routine updates. All business names, tables, columns, IDs, and records are fictional. PostgreSQL-specific syntax appears throughout.

**Jump to** [Setup](#practice-setup) · [Filters](#select-and-filter) · [Joins](#joins) · [Counts](#counts-and-aggregates) · [CTEs](#ctes-and-subqueries) · [Reconciliation](#reconciliation-and-data-quality) · [Windows](#window-functions) · [Dates](#date-and-time-recipes) · [Writes](#insert-update-and-delete) · [Plans](#query-plans-and-indexes) · [psql](#psql-shortcuts)

## Practice setup

Run this block once in a scratch PostgreSQL session. The temporary tables last for that session. Read examples assume the original sample data.

```sql
CREATE TEMP TABLE demo_accounts (
    account_id integer PRIMARY KEY,
    account_name text NOT NULL,
    region_code text
);

CREATE TEMP TABLE demo_shipments (
    shipment_id integer PRIMARY KEY,
    account_id integer NOT NULL REFERENCES demo_accounts (account_id),
    shipment_ref text NOT NULL,
    shipment_state text NOT NULL,
    created_at timestamptz NOT NULL,
    delivered_at timestamptz,
    fee_amount numeric(10, 2) NOT NULL
);

CREATE TEMP TABLE demo_manifest (
    account_id integer NOT NULL REFERENCES demo_accounts (account_id),
    shipment_ref text NOT NULL,
    PRIMARY KEY (account_id, shipment_ref)
);

INSERT INTO demo_accounts (account_id, account_name, region_code)
VALUES
    (101, 'Juniper Kite Works', 'NORTH'),
    (102, 'Paper Comet Supply', 'SOUTH'),
    (103, 'Copper Finch Studio', NULL);

INSERT INTO demo_shipments
    (shipment_id, account_id, shipment_ref, shipment_state,
     created_at, delivered_at, fee_amount)
VALUES
    (901, 101, 'BOX-A', 'delivered', '2026-04-01 12:00+00', '2026-04-02 14:00+00', 12.50),
    (902, 101, 'BOX-B', 'queued',    '2026-04-03 16:00+00', NULL,                    8.25),
    (903, 101, 'BOX-B', 'queued',    '2026-04-03 17:00+00', NULL,                    8.25),
    (904, 102, 'BOX-A', 'delivered', '2026-04-05 12:00+00', '2026-04-05 19:00+00', 15.00),
    (905, 102, 'BOX-C', 'queued',    '2026-05-01 00:00+00', NULL,                   10.00);

INSERT INTO demo_manifest (account_id, shipment_ref)
VALUES (101, 'BOX-A'), (101, 'BOX-Z'), (102, 'BOX-A'), (102, 'BOX-C');
```

One shipment row represents one intake record. A shipment reference can repeat across accounts, so match business records on **both** `account_id` and `shipment_ref`. Within an account, repeated references are a data quality finding. The manifest contains one row per expected account and reference pair.

## Select and filter

```sql
SELECT shipment_id, shipment_ref, shipment_state, created_at
FROM demo_shipments
WHERE shipment_state IN ('queued', 'delivered')
  AND created_at >= TIMESTAMPTZ '2026-04-01 00:00+00'
  AND created_at <  TIMESTAMPTZ '2026-05-01 00:00+00'
ORDER BY created_at DESC, shipment_id DESC
LIMIT 25;
```

| Need | Pattern |
| --- | --- |
| Match text case-insensitively | `shipment_ref ILIKE 'box-%'` |
| Find missing values | `delivered_at IS NULL` |
| Compare nullable values | `old_value IS DISTINCT FROM new_value` |
| Display a fallback | `COALESCE(region_code, 'UNASSIGNED')` |
| Normalize blank text | `NULLIF(btrim(region_code), '')` |
| Group conditions | `WHERE account_id = 101 AND (shipment_state = 'queued' OR fee_amount > 10)` |
| Assign a reporting label | `CASE WHEN delivered_at IS NULL THEN 'open' ELSE 'complete' END` |

`BETWEEN` includes both endpoints. Use `>= start AND < end` for adjacent timestamp windows. Add a unique tie-breaker to `ORDER BY` when row order matters.

## Joins

| Join | Result |
| --- | --- |
| `INNER JOIN` | Rows with a match on both sides |
| `LEFT JOIN` | Every row from the left, with NULLs for missing right-side fields |
| `FULL OUTER JOIN` | All matches and unmatched rows from either side |

### Include accounts with zero matching shipments

```sql
SELECT a.account_id, a.account_name, COUNT(s.shipment_id) AS april_shipments
FROM demo_accounts AS a
LEFT JOIN demo_shipments AS s
    ON s.account_id = a.account_id
   AND s.created_at >= TIMESTAMPTZ '2026-04-01 00:00+00'
   AND s.created_at <  TIMESTAMPTZ '2026-05-01 00:00+00'
GROUP BY a.account_id, a.account_name
ORDER BY a.account_id;
```

Expected counts for accounts 101, 102, and 103 are **3, 1, and 0**. Keep right-side filters in `ON` here to preserve accounts with zero matches. `COUNT(s.shipment_id)` counts matched rows because the shipment ID is NULL on an unmatched row.

Before joining two detail tables, check whether their keys repeat on both sides. A key with three rows on one side and two on the other produces six matches. Aggregate each side to the intended grain before joining when the report needs one row per key.

## Counts and aggregates

| Expression | Counts or returns |
| --- | --- |
| `COUNT(*)` | Every row |
| `COUNT(delivered_at)` | Rows with a non-NULL delivery time |
| `COUNT(DISTINCT shipment_ref)` | Distinct non-NULL references |
| `COUNT(DISTINCT (account_id, shipment_ref))` | Distinct account and reference pairs in this sample |
| `COUNT(*) FILTER (WHERE shipment_state = 'delivered')` | Delivered rows |
| `COALESCE(SUM(fee_amount), 0)` | Total fees, with zero for empty input |
| `AVG(fee_amount)` | Mean across non-NULL fees |

```sql
SELECT
    account_id,
    COUNT(*) AS shipment_rows,
    COUNT(DISTINCT shipment_ref) AS distinct_refs,
    COUNT(*) FILTER (WHERE shipment_state = 'delivered') AS delivered_rows,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE shipment_state = 'delivered')
        / NULLIF(COUNT(*), 0),
        1
    ) AS delivered_pct
FROM demo_shipments
GROUP BY account_id
HAVING COUNT(*) >= 2
ORDER BY shipment_rows DESC, account_id;
```

`WHERE` filters rows before grouping. `HAVING` filters groups after aggregation. Use a decimal operand such as `100.0` to preserve fractional results when dividing counts.

## CTEs and subqueries

A common table expression (CTE) names an intermediate result for use in the same statement. This example calculates account totals and then filters them in the outer query.

```sql
WITH shipment_totals AS (
    SELECT account_id, SUM(fee_amount) AS total_fees
    FROM demo_shipments
    GROUP BY account_id
)
SELECT a.account_name, t.total_fees
FROM shipment_totals AS t
JOIN demo_accounts AS a ON a.account_id = t.account_id
WHERE t.total_fees > (
    SELECT AVG(total_fees)
    FROM shipment_totals
)
ORDER BY t.total_fees DESC, a.account_id;
```

## Reconciliation and data quality

### Detect duplicates at the business key

```sql
SELECT account_id, shipment_ref, COUNT(*) AS row_count
FROM demo_shipments
GROUP BY account_id, shipment_ref
HAVING COUNT(*) > 1
ORDER BY row_count DESC, account_id, shipment_ref;
```

Expected result is `(101, 'BOX-B', 2)`.

### Find expected references with no intake record

```sql
SELECT m.account_id, m.shipment_ref
FROM demo_manifest AS m
WHERE NOT EXISTS (
    SELECT 1
    FROM demo_shipments AS s
    WHERE s.account_id = m.account_id
      AND s.shipment_ref = m.shipment_ref
)
ORDER BY m.account_id, m.shipment_ref;
```

Expected result is `(101, 'BOX-Z')`. `NOT EXISTS` avoids the SQL NULL pitfall of `NOT IN` when the subquery can return NULL.

### Compare both directions in one result

```sql
WITH received AS (
    SELECT account_id, shipment_ref, COUNT(*) AS intake_rows
    FROM demo_shipments
    GROUP BY account_id, shipment_ref
)
SELECT
    account_id,
    shipment_ref,
    COALESCE(r.intake_rows, 0) AS intake_rows,
    CASE
        WHEN r.account_id IS NULL THEN 'missing'
        WHEN m.account_id IS NULL THEN 'unexpected'
        ELSE 'matched'
    END AS match_status
FROM demo_manifest AS m
FULL OUTER JOIN received AS r USING (account_id, shipment_ref)
ORDER BY account_id, shipment_ref;
```

The missing reference is `BOX-Z` for account 101. That same account has an unexpected `BOX-B` with two intake rows.

## Window functions

### Keep the latest record per business key

```sql
WITH ranked AS (
    SELECT
        shipment_id,
        account_id,
        shipment_ref,
        created_at,
        ROW_NUMBER() OVER (
            PARTITION BY account_id, shipment_ref
            ORDER BY created_at DESC, shipment_id DESC
        ) AS row_num
    FROM demo_shipments
)
SELECT shipment_id, account_id, shipment_ref, created_at
FROM ranked
WHERE row_num = 1
ORDER BY account_id, shipment_ref;
```

For account 101 and `BOX-B`, this keeps shipment 903. The ID breaks ties when timestamps are equal.

| Function or pattern | Use |
| --- | --- |
| `ROW_NUMBER() OVER (PARTITION BY account_id ORDER BY created_at, shipment_id)` | Number rows within each account |
| `DENSE_RANK() OVER (ORDER BY fee_amount DESC)` | Rank fees with ties and no gaps |
| `LAG(created_at) OVER (PARTITION BY account_id ORDER BY created_at, shipment_id)` | Get the previous timestamp within each account |
| `SUM(fee_amount) OVER (ORDER BY created_at, shipment_id ROWS UNBOUNDED PRECEDING)` | Calculate a running total across all shipments |

## Date and time recipes

### Daily counts by Eastern calendar date, including dates with zero shipments

```sql
WITH days AS (
    SELECT day_start::date AS day
    FROM generate_series(
        TIMESTAMP '2026-04-01',
        TIMESTAMP '2026-04-06',
        INTERVAL '1 day'
    ) AS calendar(day_start)
),
daily AS (
    SELECT
        (created_at AT TIME ZONE 'America/New_York')::date AS day,
        COUNT(*) AS shipment_rows
    FROM demo_shipments
    WHERE created_at >= TIMESTAMPTZ '2026-04-01 00:00 America/New_York'
      AND created_at <  TIMESTAMPTZ '2026-04-07 00:00 America/New_York'
    GROUP BY 1
)
SELECT days.day, COALESCE(daily.shipment_rows, 0) AS shipment_rows
FROM days
LEFT JOIN daily USING (day)
ORDER BY days.day;
```

The result has six rows with counts **1, 0, 2, 0, 1, 0**. Use a named timezone for local calendar boundaries so PostgreSQL applies daylight saving time. Comparing the raw timestamp in `WHERE` can use an ordinary index on that timestamp.

| Need | Pattern |
| --- | --- |
| Last 24 elapsed hours | `created_at >= CURRENT_TIMESTAMP - INTERVAL '24 hours' AND created_at < CURRENT_TIMESTAMP` |
| Month bucket in UTC | `date_trunc('month', created_at AT TIME ZONE 'UTC')::date` |
| Delivery duration | `delivered_at - created_at` |
| Duration in hours | `EXTRACT(EPOCH FROM (delivered_at - created_at)) / 3600.0` |

For week-over-week or month-over-month reports, use the same timezone and comparable periods. Divide by `NULLIF(previous_count, 0)` for percentage change.

## Insert, update, and delete

### Preview an update and inspect changed rows

```sql
BEGIN;

SELECT shipment_id, shipment_state
FROM demo_shipments
WHERE shipment_id = 902 AND shipment_state = 'queued'
FOR UPDATE;

UPDATE demo_shipments
SET shipment_state = 'held'
WHERE shipment_id = 902 AND shipment_state = 'queued'
RETURNING shipment_id, shipment_state;

ROLLBACK;
```

The update returns shipment 902 with state `held`. Use `COMMIT` in place of `ROLLBACK` when you intend to keep a verified change.

### Insert a manifest entry or skip an existing pair

```sql
BEGIN;

INSERT INTO demo_manifest (account_id, shipment_ref)
VALUES (103, 'BOX-D')
ON CONFLICT (account_id, shipment_ref) DO NOTHING
RETURNING account_id, shipment_ref;

ROLLBACK;
```

The conflict target uses the manifest's composite primary key. A skipped row produces no `RETURNING` output.

### Delete one known row within a transaction

```sql
BEGIN;

DELETE FROM demo_shipments
WHERE shipment_id = 903
RETURNING shipment_id, account_id, shipment_ref;

ROLLBACK;
```

## Query plans and indexes

```sql
EXPLAIN
SELECT shipment_id, created_at
FROM demo_shipments
WHERE account_id = 101
  AND created_at >= TIMESTAMPTZ '2026-04-01 00:00+00'
  AND created_at <  TIMESTAMPTZ '2026-05-01 00:00+00';
```

For actual row counts, timing, and buffer usage, use `EXPLAIN (ANALYZE, BUFFERS)`. `ANALYZE` executes the statement, including writes when used on data-changing queries.

```sql
CREATE INDEX demo_shipments_account_created_idx
    ON demo_shipments (account_id, created_at);
```

This index supports account equality followed by a timestamp range. A sequential scan is normal on the tiny practice table. On larger tables, compare estimated and actual row counts and inspect which operations read or process the most rows.

## psql shortcuts

Enter these in PostgreSQL's interactive `psql` client.

| Shortcut | Action |
| --- | --- |
| `\conninfo` | Show the current database connection |
| `\dt` | List visible tables |
| `\d demo_shipments` | Describe the sample table |
| `\timing on` | Show statement execution times |
| `\x auto` | Expand wide results when needed |
| `\pset null '[NULL]'` | Display a visible marker for SQL NULL |
| `\h SELECT` | Show SQL syntax help for SELECT |
| `\i practice.sql` | Run a local SQL file |
| `\q` | Exit psql |

Export a result on the machine running `psql`. Enter the command on one line.

```text
\copy (SELECT account_id, COUNT(*) AS shipment_rows FROM demo_shipments GROUP BY account_id ORDER BY account_id) TO 'shipment_counts.csv' WITH (FORMAT csv, HEADER true)
```
