#!/usr/bin/env bash
# Create the Lakebase serving layer with the Databricks CLI (Lakebase Autoscaling API).
# Run from the repo root, e.g. in the workspace Web Terminal:  bash lakebase/setup.sh dev
set -euo pipefail
ENV="${1:-dev}"
PROJECT="access-ops"
BRANCH="projects/${PROJECT}/branches/production"
PGDB="databricks_postgres"

# 1. Project (Free Edition allows one). Skip if it already exists.
if ! databricks postgres get-project "projects/${PROJECT}" >/dev/null 2>&1; then
  databricks postgres create-project "${PROJECT}"
fi

# 2. UC schema that holds the synced tables (and the sync pipelines' storage).
python scripts/run_sql.py -e "CREATE SCHEMA IF NOT EXISTS ops_${ENV}.serving COMMENT 'Synced tables served from Lakebase (access-ops)'" --env "${ENV}"

# 3. Synced tables: UC name ops_<env>.serving.<table>  ==  Postgres table serving.<table>.
sync() {  # $1 target table, $2 source table, $3 JSON array of primary key columns
  if databricks postgres get-synced-table "synced_tables/ops_${ENV}.serving.$1" >/dev/null 2>&1; then
    echo "synced table ops_${ENV}.serving.$1 exists"; return
  fi
  databricks postgres create-synced-table "ops_${ENV}.serving.$1" --json "{
    \"spec\": {
      \"source_table_full_name\": \"$2\",
      \"branch\": \"${BRANCH}\",
      \"postgres_database\": \"${PGDB}\",
      \"primary_key_columns\": $3,
      \"scheduling_policy\": \"SNAPSHOT\",
      \"create_database_objects_if_missing\": true,
      \"new_pipeline_spec\": {\"storage_catalog\": \"ops_${ENV}\", \"storage_schema\": \"serving\"}
    }
  }"
}
sync nemt_rides          "health_${ENV}.gold.fct_nemt_rides"               '["ride_id"]'
sync zone_access_metrics "exchange_${ENV}.products.zone_access_metrics"    '["pu_location_id","hour_of_day"]'

echo "Done. Next: run lakebase/schema.sql in the Lakebase SQL editor, then deploy the app."
