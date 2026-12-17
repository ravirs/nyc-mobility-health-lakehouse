# Operations runbook

These are the day-2 procedures for the platform. Run every command from the repo root, either in the workspace Web Terminal or on a laptop with the Databricks CLI. Replace `-t dev` with `-t prod` for production.

!!! warning "Free Edition runs one pipeline update at a time"
    If a command fails with *"another update is active"*, wait for the running update to finish. Check **Jobs & Pipelines** first.

## Daily health check (2 minutes)

| Check | Where | Healthy looks like |
|---|---|---|
| Last refresh | `daily_refresh` job runs | Green, under 10 minutes |
| Data quality | Pipeline event log, expectations panel | Dropped rows in `silver.trips` under 1% |
| Privacy guardrail | `exchange` pipeline | No `k_anonymity` expectation failures |
| PHI access | `SELECT * FROM ops_prod.audit.phi_access_log WHERE event_date = current_date()` | Only expected groups and service principals |
| Spend | `SELECT * FROM ops_prod.cost.usage_by_domain` | No domain doubled week over week |

## Backfill a time range (mobility)

TLC files are monthly and immutable, so a backfill means landing more months. Auto Loader picks up only the new files.

```bash
# 1. Land the months (notebook widget "months", comma separated)
databricks bundle run daily_refresh -t dev \
  --params months=2023-10,2023-11,2023-12
# 2. Gold is materialized views, so it recomputes from silver automatically.
```

The `trips` dedupe works within a watermark. A backfill far older than that watermark should be followed by a full refresh of the affected tables only:

```bash
databricks pipelines start-update <mobility_pipeline_id> --refresh-selection trips,fct_zone_hourly,fct_zone_pair_travel_time --full-refresh-selection trips
```

## Reprocess a bad file

What happens to a bad file depends on how bad it is.

1. **Schema drift** (a new or renamed column). Auto Loader puts the values in `_rescued_data`, and the `no_schema_drift` expectation warns. Nothing is lost.
2. **Bad values** (negative fares, impossible timestamps). The expectations drop those rows, and the event log counts them.
3. **A wholly wrong file.** Use the steps below.

To fix a wholly wrong file:

```sql
-- a. Find which rows came from the file
SELECT _metadata.file_path, count(*) FROM mobility_dev.bronze.yellow_trips_raw GROUP BY 1;
```

```bash
# b. Move the bad file out of landing (keep it for the post-mortem)
databricks fs mv dbfs:/Volumes/mobility_dev/landing/raw/tlc/yellow/<file> \
                 dbfs:/Volumes/mobility_dev/landing/quarantine/<file>
# c. Land the corrected file under a NEW name (Auto Loader skips names it has seen)
# d. Full refresh bronze and silver for that flow, so the bad rows disappear
databricks pipelines start-update <mobility_pipeline_id> \
  --full-refresh-selection yellow_trips_raw,trips
```

The health domain works the same way under `/Volumes/health_<env>/landing/raw/`. To rebuild it from scratch, run the one-shot job. It wipes landing, generates a new batch, does a full refresh of health and exchange, and retrains the model:

```bash
databricks bundle run regenerate_health -t dev
bash lakebase/refresh.sh dev     # the Lakebase synced tables are snapshots: re-sync them
```

## When the health pipeline fails on `synthetic_ssn`

The catalog-level ABAC mask also applies to the pipeline's own read of bronze. If the pipeline's run-as identity is not in an exempt group, the SSN expectation sees masked values and fails.

- **Fix:** add the run-as identity to `health_engineers` (in production, a service principal), then re-apply the policies:

```bash
python scripts/run_sql.py -f governance/abac/policies.sql --env dev
```

## Rotate secrets

| Secret | Used by | Rotate |
|---|---|---|
| `DATABRICKS_CLIENT_ID` / `DATABRICKS_CLIENT_SECRET` | GitHub `deploy.yml` (service principal) | Workspace settings → Identity and access → Service principals → Secrets → *Generate secret*. Update the GitHub secret, run **Deploy** manually, then delete the old secret. |
| `DATABRICKS_TOKEN` (personal access token fallback) | GitHub CI validation | Settings → Developer → Access tokens. Create the new token with a 90-day lifetime, update the GitHub secret, then revoke the old one. |
| Lakebase credentials | Access Ops app | None needed. The app gets short-lived OAuth credentials from its service principal, so there is no password to rotate. |

After any rotation, confirm both the latest **CI** and **Deploy** runs are green in GitHub Actions.

## Promote a change to prod

1. Merge to `main`. CI runs tests, lint and data-contract validation.
2. `deploy.yml` deploys the bundle to `prod` once its secrets are set. Until then, deploy by hand:

```bash
databricks bundle deploy -t prod
databricks bundle run apply_governance -t prod
databricks bundle run daily_refresh -t prod
```

## Incident: suspected PHI exposure

1. Revoke first, investigate second: `REVOKE SELECT ON CATALOG health_prod FROM <principal>`.
2. Scope it: `ops_prod.audit.phi_access_log` filtered by principal and time window.
3. Check lineage: `ops_prod.audit.exchange_lineage` tells you whether any product read the table.
4. Fix the control in code (`governance/`), re-run `apply_governance`, and add a test or expectation that would have caught it.
