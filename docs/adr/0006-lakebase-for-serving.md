# ADR-0006: Lakebase for operational serving

**Status:** Accepted · **Date:** 2026-12-16

## Context
The Access Ops app needs millisecond lookups by patient and ride ID, and it lets coordinators write notes back. SQL warehouses are optimised for analytics, not high-concurrency point reads and OLTP writes.

## Options
1. Query a SQL warehouse directly from the app.
2. External Postgres plus a custom reverse-ETL.
3. **Lakebase (managed Postgres in Databricks)** with synced tables from gold.

## Decision
Option 3. Synced tables keep Postgres in step with Delta without custom code, governance stays in Unity Catalog, and app write-backs (coordinator notes) land in Postgres and can be brought back into the lakehouse.

## Consequences
- (+) Proper OLTP latency and transactional writes, with no extra vendor.
- (+) Scale-to-zero keeps Free Edition usage low.
- (-) Row filters do not carry into Postgres automatically. The app enforces borough scoping with the caller's identity, and we document this explicitly as a gap an interviewer may probe.
