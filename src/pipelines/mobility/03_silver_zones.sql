-- Silver zone change feed, typed. Feeds the SCD2 dimension in gold.
CREATE OR REFRESH STREAMING TABLE silver.zones_cdc (
  CONSTRAINT valid_location EXPECT (location_id IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT has_effective_ts EXPECT (effective_ts IS NOT NULL) ON VIOLATION FAIL UPDATE
)
COMMENT 'Taxi zone versions as a change feed (one row per zone per effective_ts).'
TBLPROPERTIES ('quality' = 'silver')
AS SELECT
  CAST(LocationID AS INT)        AS location_id,
  Borough                        AS borough,
  Zone                           AS zone_name,
  service_zone,
  CAST(effective_ts AS TIMESTAMP) AS effective_ts
FROM STREAM(bronze.taxi_zones_raw);
