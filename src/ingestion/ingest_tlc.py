# Databricks notebook source
# MAGIC %md
# MAGIC # Ingest NYC TLC trip data into the mobility landing volume
# MAGIC
# MAGIC Downloads monthly yellow-taxi parquet files and the taxi zone lookup into
# MAGIC `/Volumes/mobility_<env>/landing/raw/`. Files are immutable once landed; the pipeline
# MAGIC picks up new files incrementally with Auto Loader.
# MAGIC
# MAGIC **Free Edition note:** serverless outbound internet is limited to trusted domains. If the
# MAGIC download is blocked, this notebook falls back to the built-in `samples.nyctaxi.trips`
# MAGIC table, or you can upload the parquet files to the volume through the Catalog UI.

# COMMAND ----------

dbutils.widgets.text("env", "dev")
dbutils.widgets.text("months", "2024-01,2024-02,2024-03")
dbutils.widgets.dropdown("simulate_zone_change", "true", ["true", "false"])

env = dbutils.widgets.get("env")
months = [m.strip() for m in dbutils.widgets.get("months").split(",") if m.strip()]
root = f"/Volumes/mobility_{env}/landing/raw"
TLC = "https://d37ci6vzurychx.cloudfront.net"

# COMMAND ----------

import os
import shutil
import urllib.request


def download(url: str, dest: str) -> bool:
    """Download once; landed files are never overwritten (immutability of landing)."""
    if os.path.exists(dest):
        print(f"skip (exists): {dest}")
        return True
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    tmp = dest + ".part"
    try:
        with urllib.request.urlopen(url, timeout=120) as r, open(tmp, "wb") as f:
            shutil.copyfileobj(r, f, length=8 * 1024 * 1024)
        os.replace(tmp, dest)
        print(f"landed: {dest}")
        return True
    except Exception as e:  # noqa: BLE001 - report and fall back
        print(f"download failed for {url}: {e}")
        if os.path.exists(tmp):
            os.remove(tmp)
        return False

# COMMAND ----------

ok = True
for m in months:
    yyyy, mm = m.split("-")
    ok &= download(f"{TLC}/trip-data/yellow_tripdata_{m}.parquet", f"{root}/tlc/yellow/{yyyy}/{mm}/yellow_tripdata_{m}.parquet")

zones_ok = download(f"{TLC}/misc/taxi_zone_lookup.csv", f"{root}/zones/v1/taxi_zone_lookup.csv")

# COMMAND ----------

# MAGIC %md
# MAGIC ### Fallback: built-in sample data
# MAGIC `samples.nyctaxi.trips` has a different schema, so we reshape it to the TLC column names
# MAGIC the pipeline expects and land it as parquet.

# COMMAND ----------

if not ok:
    from pyspark.sql import functions as F

    fallback = f"{root}/tlc/yellow/sample/"
    if not os.path.exists(fallback):
        (spark.table("samples.nyctaxi.trips")
            .select(
                F.lit(1).cast("int").alias("VendorID"),
                F.col("tpep_pickup_datetime"),
                F.col("tpep_dropoff_datetime"),
                F.lit(1.0).alias("passenger_count"),
                F.col("trip_distance"),
                # The sample has ZIP codes, not zone ids; map deterministically into 1..263 for demo purposes.
                (F.abs(F.hash("pickup_zip")) % 263 + 1).cast("int").alias("PULocationID"),
                (F.abs(F.hash("dropoff_zip")) % 263 + 1).cast("int").alias("DOLocationID"),
                F.lit(1).cast("long").alias("payment_type"),
                F.col("fare_amount"),
                F.lit(0.0).alias("tip_amount"),
                F.col("fare_amount").alias("total_amount"),
            )
            .write.mode("errorifexists").parquet(fallback))
        print(f"landed fallback sample into {fallback}")

# COMMAND ----------

# MAGIC %md
# MAGIC ### Simulate a zone boundary change (to demonstrate SCD Type 2)
# MAGIC Writes a v2 zone file effective 2024-02-01 in which two zones are renamed and one is
# MAGIC moved to a different service zone. Every zone file carries an `effective_ts` column.

# COMMAND ----------

import csv

v1 = f"{root}/zones/v1/taxi_zone_lookup.csv"
v1_stamped = f"{root}/zones/stamped/v1.csv"
v2_stamped = f"{root}/zones/stamped/v2.csv"

if zones_ok and not os.path.exists(v1_stamped):
    with open(v1) as f:
        rows = list(csv.DictReader(f))
    os.makedirs(os.path.dirname(v1_stamped), exist_ok=True)
    fields = list(rows[0].keys()) + ["effective_ts"]
    with open(v1_stamped, "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        for r in rows:
            w.writerow({**r, "effective_ts": "2024-01-01T00:00:00"})
    if dbutils.widgets.get("simulate_zone_change") == "true":
        changes = {"4": {"Zone": "Alphabet City / East Village South"}, "7": {"service_zone": "Green Zone"}, "12": {"Zone": "Battery Park (Wagner)"}}
        with open(v2_stamped, "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=fields)
            w.writeheader()
            for r in rows:
                if r["LocationID"] in changes:
                    w.writerow({**r, **changes[r["LocationID"]], "effective_ts": "2024-02-01T00:00:00"})
    print("zone files stamped")
