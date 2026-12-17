"""Silver trips: typed, validated, deduplicated.

Written in Python to show expectations-as-dicts, watermark-based dedupe and liquid clustering.
"""
from pyspark import pipelines as dp
from pyspark.sql import functions as F

TRIP_RULES_DROP = {
    "valid_duration": "dropoff_ts > pickup_ts AND duration_min <= 360",
    "valid_distance": "trip_distance BETWEEN 0 AND 200",
    "known_pickup_zone": "pu_location_id BETWEEN 1 AND 265",
    "known_dropoff_zone": "do_location_id BETWEEN 1 AND 265",
    "in_requested_window": "pickup_ts >= '2009-01-01'",
}
TRIP_RULES_WARN = {
    "non_negative_fare": "fare_amount >= 0",
    "no_schema_drift": "_rescued_data IS NULL",
}


@dp.table(
    name="silver.trips",
    comment="Validated yellow taxi trips. Key: trip_id. Late duplicates within 1 day are removed.",
    cluster_by=["pickup_date", "pu_location_id"],
    table_properties={"quality": "silver"},
)
@dp.expect_all_or_drop(TRIP_RULES_DROP)
@dp.expect_all(TRIP_RULES_WARN)
def trips():
    raw = spark.readStream.table("bronze.yellow_trips_raw")  # noqa: F821 - spark is injected by the pipeline runtime
    rescued = F.col("_rescued_data") if "_rescued_data" in raw.columns else F.lit(None).cast("string")
    typed = raw.select(
        F.sha2(F.concat_ws("|", "VendorID", "tpep_pickup_datetime", "tpep_dropoff_datetime", "PULocationID", "DOLocationID"), 256).alias("trip_id"),
        F.col("VendorID").cast("int").alias("vendor_id"),
        F.col("tpep_pickup_datetime").cast("timestamp").alias("pickup_ts"),
        F.col("tpep_dropoff_datetime").cast("timestamp").alias("dropoff_ts"),
        F.col("passenger_count").cast("int").alias("passenger_count"),
        F.col("trip_distance").cast("double").alias("trip_distance"),
        F.col("PULocationID").cast("int").alias("pu_location_id"),
        F.col("DOLocationID").cast("int").alias("do_location_id"),
        F.col("payment_type").cast("int").alias("payment_type"),
        F.col("fare_amount").cast("decimal(10,2)").alias("fare_amount"),
        F.col("tip_amount").cast("decimal(10,2)").alias("tip_amount"),
        F.col("total_amount").cast("decimal(10,2)").alias("total_amount"),
        rescued.alias("_rescued_data"),
        F.col("_source_file"),
        F.col("_ingested_at"),
    )
    return (
        typed.withColumn("duration_min", (F.unix_timestamp("dropoff_ts") - F.unix_timestamp("pickup_ts")) / 60.0)
        .withColumn("pickup_date", F.to_date("pickup_ts"))
        .withWatermark("pickup_ts", "1 day")
        .dropDuplicatesWithinWatermark(["trip_id"])
    )
