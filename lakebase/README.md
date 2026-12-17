# Lakebase serving layer (Phase 4)

Lakebase is managed Postgres inside Databricks. Free Edition allows **one Lakebase project** with scale-to-zero compute, which is enough for this app. See [ADR-0006](../docs/adr/0006-lakebase-for-serving.md).

Everything below runs from the workspace **Web Terminal** (repo root), where the CLI is already authenticated.

## 1. Project and synced tables
```bash
bash lakebase/setup.sh dev
```
Creates the `access-ops` project (Lakebase Autoscaling, Postgres 17, branch `production`) and two **snapshot** synced tables. The UC name `ops_dev.serving.<table>` maps to the Postgres table `serving.<table>` in `databricks_postgres`:

| Source (Unity Catalog) | Synced table | Primary key | Rows (first run) |
|---|---|---|---|
| `health_dev.gold.fct_nemt_rides` | `ops_dev.serving.nemt_rides` | `ride_id` | 31,737 |
| `exchange_dev.products.zone_access_metrics` | `ops_dev.serving.zone_access_metrics` | `pu_location_id, hour_of_day` | 1,979 |

Snapshot mode because the sources are materialized views. Switch to Triggered once change data feed is on, and add a refresh step to `daily_refresh`.

## 2. Write-back table and app grants
```bash
pip install "psycopg[binary]"
python lakebase/apply_schema.py lakebase/schema.sql
SP=$(databricks apps get access-ops-dev -o json | python -c 'import json,sys; print(json.load(sys.stdin)["service_principal_client_id"])')
python lakebase/apply_schema.py lakebase/grant_app.sql --app-role $SP
```
`apply_schema.py` gets the host and a short-lived OAuth credential from the CLI, so no password is stored anywhere.

## 3. Deploy the app
`resources/apps.yml` attaches the Lakebase database as a `postgres` app resource (`CAN_CONNECT_AND_CREATE`). Databricks creates a Postgres role for the app's service principal and injects `PGHOST`, `PGDATABASE`, `PGUSER`, `PGPORT` and `PGSSLMODE`.
```bash
databricks bundle deploy -t dev
databricks bundle run access_ops -t dev
```
Run the grants in step 2 after the first deploy (the role exists only once the app does).

## Governance gap (say this in the interview)
Unity Catalog row filters and masks do **not** follow data into Postgres. So:
- only gold data is synced: `fct_nemt_rides` carries a pseudonymous `patient_id` but no name, SSN or address,
- the app's role can only SELECT the synced tables and INSERT notes,
- the app applies borough scoping from the signed-in user's `care_region_*` / `phi_readers` groups. A user in no such group sees nothing.
