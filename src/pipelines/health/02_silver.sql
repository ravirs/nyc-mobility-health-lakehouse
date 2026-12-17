-- Silver for the health domain.
-- silver.patients declares its masks and row filter inline, so protection is part of the
-- table definition and cannot be forgotten. Phase 3 replaces this with tag-driven ABAC.

CREATE OR REFRESH MATERIALIZED VIEW silver.patients (
  patient_id        STRING NOT NULL,
  first_name        STRING MASK ${gov}.mask_direct_identifier,
  last_name         STRING MASK ${gov}.mask_direct_identifier,
  ssn               STRING MASK ${gov}.mask_direct_identifier,
  address           STRING MASK ${gov}.mask_direct_identifier,
  birth_date        STRING MASK ${gov}.mask_birthdate,
  gender            STRING,
  borough           STRING,
  home_location_id  INT,
  medicaid          BOOLEAN,
  CONSTRAINT has_id EXPECT (patient_id IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT synthetic_ssn EXPECT (ssn LIKE '999-%') ON VIOLATION FAIL UPDATE
)
WITH ROW FILTER ${gov}.borough_filter ON (borough)
COMMENT 'Patients, one row per patient. PHI columns masked; rows filtered by care region.'
TBLPROPERTIES ('quality' = 'silver')
AS SELECT
  Id                               AS patient_id,
  FIRST                            AS first_name,
  LAST                             AS last_name,
  SSN                              AS ssn,
  ADDRESS                          AS address,
  CAST(BIRTHDATE AS STRING)        AS birth_date,
  GENDER                           AS gender,
  BOROUGH                          AS borough,
  CAST(HOME_LOCATION_ID AS INT)    AS home_location_id,
  CAST(MEDICAID AS BOOLEAN)        AS medicaid
FROM bronze.patients_raw
QUALIFY row_number() OVER (PARTITION BY Id ORDER BY _ingested_at DESC) = 1;

CREATE OR REFRESH STREAMING TABLE silver.organizations_cdc
COMMENT 'Facility change feed for the SCD2 facility dimension.'
AS SELECT
  Id AS facility_id, NAME AS facility_name, CAST(LOCATION_ID AS INT) AS location_id,
  BOROUGH AS borough, _ingested_at AS effective_ts
FROM STREAM(bronze.organizations_raw);

CREATE OR REFRESH STREAMING TABLE silver.encounters (
  CONSTRAINT valid_status EXPECT (status IN ('completed', 'no_show')) ON VIOLATION DROP ROW
)
COMMENT 'Appointments. RESTRICTED.'
AS SELECT
  Id AS encounter_id, PATIENT AS patient_id, ORGANIZATION AS facility_id,
  CAST(START AS TIMESTAMP) AS appointment_ts, ENCOUNTERCLASS AS encounter_class, STATUS AS status
FROM STREAM(bronze.encounters_raw);

CREATE OR REFRESH STREAMING TABLE silver.nemt_rides (
  CONSTRAINT ordered_times EXPECT (dropoff_ts > actual_pickup_ts) ON VIOLATION DROP ROW,
  CONSTRAINT known_zones EXPECT (pu_location_id BETWEEN 1 AND 265 AND do_location_id BETWEEN 1 AND 265) ON VIOLATION DROP ROW
)
COMMENT 'NEMT rides with lateness metrics. RESTRICTED.'
AS SELECT
  RIDE_ID AS ride_id, ENCOUNTER_ID AS encounter_id, PATIENT_ID AS patient_id, ORGANIZATION_ID AS facility_id,
  CAST(PU_LOCATION_ID AS INT) AS pu_location_id, CAST(DO_LOCATION_ID AS INT) AS do_location_id,
  CAST(APPOINTMENT_TS AS TIMESTAMP) AS appointment_ts,
  CAST(SCHEDULED_PICKUP_TS AS TIMESTAMP) AS scheduled_pickup_ts,
  CAST(ACTUAL_PICKUP_TS AS TIMESTAMP) AS actual_pickup_ts,
  CAST(DROPOFF_TS AS TIMESTAMP) AS dropoff_ts,
  VENDOR AS vendor,
  (unix_timestamp(CAST(DROPOFF_TS AS TIMESTAMP)) - unix_timestamp(CAST(APPOINTMENT_TS AS TIMESTAMP))) / 60.0 AS minutes_late
FROM STREAM(bronze.nemt_rides_raw);
