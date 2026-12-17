#!/usr/bin/env bash
# Re-sync the SNAPSHOT synced tables after the source Delta tables change
# (for example after the regenerate_health job). Free Edition runs one pipeline
# at a time, so the tables are refreshed one after another.
#   bash lakebase/refresh.sh dev
set -euo pipefail
ENV="${1:-dev}"

for t in nemt_rides zone_access_metrics; do
  pid=$(databricks postgres get-synced-table "synced_tables/ops_${ENV}.serving.${t}" -o json \
        | python -c "import json,sys; print(json.load(sys.stdin)['status']['pipeline_id'])")
  echo "refreshing ops_${ENV}.serving.${t} (pipeline ${pid})"
  databricks pipelines start-update "${pid}" >/dev/null
  sleep 15
  while :; do
    state=$(databricks pipelines get "${pid}" -o json | python -c "import json,sys; print(json.load(sys.stdin).get('state',''))")
    [ "${state}" = "IDLE" ] && break
    sleep 10
  done
  latest=$(databricks pipelines get "${pid}" -o json \
        | python -c "import json,sys; u=json.load(sys.stdin).get('latest_updates',[{}]); print(u[0].get('state',''))")
  echo "  -> ${latest}"
done
