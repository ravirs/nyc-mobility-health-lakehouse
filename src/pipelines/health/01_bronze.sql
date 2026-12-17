-- Bronze for the health domain. Everything here is restricted (synthetic PHI).
-- Readers: health_engineers only (see governance/sql/02_grants.sql).

CREATE OR REFRESH STREAMING TABLE bronze.patients_raw
COMMENT 'Raw synthetic patients (Synthea-compatible CSV). RESTRICTED.'
TBLPROPERTIES ('quality' = 'bronze')
AS SELECT *, _metadata.file_path AS _source_file, current_timestamp() AS _ingested_at
FROM STREAM read_files('${landing_root}/patients/', format => 'csv', header => true, schemaEvolutionMode => 'rescue');

CREATE OR REFRESH STREAMING TABLE bronze.organizations_raw
COMMENT 'Raw healthcare facilities.'
TBLPROPERTIES ('quality' = 'bronze')
AS SELECT *, _metadata.file_path AS _source_file, current_timestamp() AS _ingested_at
FROM STREAM read_files('${landing_root}/organizations/', format => 'csv', header => true, schemaEvolutionMode => 'rescue');

CREATE OR REFRESH STREAMING TABLE bronze.encounters_raw
COMMENT 'Raw encounters (appointments). RESTRICTED.'
TBLPROPERTIES ('quality' = 'bronze')
AS SELECT *, _metadata.file_path AS _source_file, current_timestamp() AS _ingested_at
FROM STREAM read_files('${landing_root}/encounters/', format => 'csv', header => true, schemaEvolutionMode => 'rescue');

CREATE OR REFRESH STREAMING TABLE bronze.nemt_rides_raw
COMMENT 'Raw non-emergency medical transport rides. RESTRICTED.'
TBLPROPERTIES ('quality' = 'bronze')
AS SELECT *, _metadata.file_path AS _source_file, current_timestamp() AS _ingested_at
FROM STREAM read_files('${landing_root}/nemt_rides/', format => 'csv', header => true, schemaEvolutionMode => 'rescue');
