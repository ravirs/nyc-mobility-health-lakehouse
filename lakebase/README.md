# Lakebase serving layer (Phase 4)

Lakebase is managed Postgres inside Databricks. Free Edition allows **one Lakebase project** with scale-to-zero compute, which is enough for this app. See [ADR-0006](../docs/adr/0006-lakebase-for-serving.md).

## 1. Create the project
Compute > Lakebase > **Create project** named `access-ops`. Keep the defaults and scale-to-zero.

## 2. Sync gold tables into Postgres
For each table below, open it in Catalog Explorer and choose **Create > Synced table** (target: the `access-ops` project, database `databricks_postgres`, schema `serving`):

| Source (Unity Catalog) | Postgres table | Primary key | Sync mode |
|---|---|---|---|
| `health_dev.gold.fct_nemt_rides` | `serving.nemt_rides` | `ride_id` | Triggered |
| `exchange_dev.products.zone_access_metrics` | `serving.zone_access_metrics` | `pu_location_id, hour_of_day` | Snapshot |

Add a step to the `daily_refresh` job afterwards to trigger the sync, so the app is never staler than gold.

## 3. Create the write-back table
Run [`schema.sql`](schema.sql) in the Lakebase SQL editor. Coordinator notes are OLTP writes that belong in Postgres, not Delta. A Lakehouse Federation connection (or a scheduled copy) brings them back into `health_dev.silver.coordinator_notes` for analytics.

## 4. Deploy the app
Uncomment `resources/apps.yml`, add the Lakebase project as an app **resource** (Compute > Apps > access-ops > Edit > Add resource > Database) so the app receives `PGHOST`, `PGDATABASE` and `PGUSER`, then run `databricks bundle deploy`.

## Governance gap (say this in the interview)
Unity Catalog row filters and masks do **not** follow data into Postgres. The app therefore:
- syncs only columns coordinators need (no SSN, name, address),
- applies borough scoping in the app based on the signed-in user's groups,
- runs as its own service principal, whose access to the sync source is audited like any other reader.
