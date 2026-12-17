# ADR-0001: Medallion architecture with Lakeflow Declarative Pipelines

**Status:** Accepted · **Date:** 2026-12-16

## Context
We need repeatable, incremental ETL with data quality enforcement, lineage and low operational overhead, on serverless compute only (Free Edition).

## Options
1. Hand-written Spark notebooks orchestrated by Jobs.
2. dbt on a SQL warehouse.
3. **Lakeflow Declarative Pipelines (formerly DLT)** with a bronze/silver/gold medallion.

## Decision
Option 3. Declarative pipelines give us incremental processing (streaming tables and materialized views), built-in expectations, automatic dependency ordering, an event log for observability, and native SCD2 via `AUTO CDC`. These are the things we would otherwise hand-build in option 1.

## Consequences
- (+) Less code, and quality rules live next to the transformation.
- (+) Lineage and the event log come for free.
- (-) Less control over physical execution, and some vendor lock-in. This is mitigated because the transformation logic is plain SQL and PySpark.
- dbt stays a valid choice for SQL-only analytics teams. We would revisit if most transformations moved to the warehouse.
