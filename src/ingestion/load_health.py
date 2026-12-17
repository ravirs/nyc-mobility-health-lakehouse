# Databricks notebook source
# MAGIC %md
# MAGIC # Load the health domain landing zone
# MAGIC
# MAGIC Generates synthetic NYC patients, facilities, encounters and NEMT rides with
# MAGIC `src/common/nemt_generator.py` (Synthea-compatible column names), using real taxi zones
# MAGIC and, when available, real travel times from `mobility_<env>.gold.fct_zone_pair_travel_time`.
# MAGIC
# MAGIC To use real Synthea output instead, run Synthea locally
# MAGIC (`./run_synthea -p 2000 "New York" "New York"` with `exporter.csv.export = true`) and upload
# MAGIC `patients.csv`, `encounters.csv` and `organizations.csv` into the matching folders.
# MAGIC
# MAGIC **All data is synthetic.** SSNs use the 999 prefix, which is never issued.

# COMMAND ----------

dbutils.widgets.text("env", "dev")
dbutils.widgets.text("patients", "2000")
dbutils.widgets.text("seed", "42")
dbutils.widgets.dropdown("force", "false", ["true", "false"])
dbutils.widgets.dropdown("reset", "false", ["true", "false"])  # wipe landing first (pair with a pipeline full refresh)
env = dbutils.widgets.get("env")

# COMMAND ----------

import os
import sys
from datetime import datetime

# Make the repo's src/ importable when run from a bundle deployment.
repo_root = os.path.abspath(os.path.join(os.getcwd(), "..", ".."))
sys.path.insert(0, repo_root)

from src.common.nemt_generator import Zone, generate, write_csvs  # noqa: E402

zones = [Zone(int(r.location_id), r.borough) for r in
         spark.sql(f"SELECT location_id, borough FROM mobility_{env}.gold.dim_zone WHERE __END_AT IS NULL").collect()]

# Real median travel minutes by (pickup zone, dropoff zone, hour) from the mobility domain.
tt = {(r.pu_zone, r.do_zone, r.hr): r.m for r in spark.sql(f"""
    SELECT pu_location_id pu_zone, do_location_id do_zone, hour_of_day hr, median_duration_min m
    FROM mobility_{env}.gold.fct_zone_pair_travel_time""").collect()}
print(f"{len(zones)} zones, {len(tt)} travel-time cells")

import random
rng = random.Random(int(dbutils.widgets.get("seed")))

def travel(pu: Zone, do: Zone, hour: int) -> float:
    base = tt.get((pu.location_id, do.location_id, hour))
    if base is None:
        base = 12 if pu.location_id == do.location_id else (22 if pu.borough == do.borough else 40)
    return max(4.0, rng.lognormvariate(0, 0.3) * base)

# COMMAND ----------

landing = f"/Volumes/health_{env}/landing/raw"
if dbutils.widgets.get("reset") == "true":
    for sub in ("patients", "organizations", "encounters", "nemt_rides"):
        dbutils.fs.rm(f"{landing}/{sub}", recurse=True)
    print("reset: cleared health landing zone")
if os.path.isdir(f"{landing}/patients") and os.listdir(f"{landing}/patients") and dbutils.widgets.get("force") != "true":
    dbutils.notebook.exit("health landing already populated; set force=true (with a new seed) to add a batch")

data = generate(zones, n_patients=int(dbutils.widgets.get("patients")), seed=int(dbutils.widgets.get("seed")), travel_minutes=travel)
batch = datetime.utcnow().strftime("batch_%Y%m%dT%H%M%S")
paths = write_csvs(data, landing, batch)
for k, v in paths.items():
    print(f"{k:14s} {len(data[k]):>8,d} rows -> {v}")
