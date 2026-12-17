-- Bronze: raw files as rows, plus ingestion metadata. Append-only.
-- Auto Loader (read_files) tracks which files were processed; schema drift goes to _rescued_data.

CREATE OR REFRESH STREAMING TABLE bronze.yellow_trips_raw
COMMENT 'Raw NYC TLC yellow taxi trips, one row per source record. Source: TLC trip record parquet.'
-- TLC parquet uses TIMESTAMP_NTZ columns, which need the Delta timestampNtz table feature.
TBLPROPERTIES ('quality' = 'bronze', 'delta.feature.timestampNtz' = 'supported')
AS SELECT
  *,
  _metadata.file_path AS _source_file,
  _metadata.file_modification_time AS _source_file_ts,
  current_timestamp() AS _ingested_at
FROM STREAM read_files(
  '${landing_root}/tlc/yellow/',
  format => 'parquet',
  schemaEvolutionMode => 'rescue'
);

CREATE OR REFRESH STREAMING TABLE bronze.taxi_zones_raw
COMMENT 'Raw taxi zone lookup files, each stamped with effective_ts. Multiple versions simulate boundary changes.'
TBLPROPERTIES ('quality' = 'bronze')
AS SELECT
  *,
  _metadata.file_path AS _source_file,
  current_timestamp() AS _ingested_at
FROM STREAM read_files(
  '${landing_root}/zones/stamped/',
  format => 'csv',
  header => true
);
