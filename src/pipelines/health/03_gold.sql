-- Gold for the health domain.

CREATE OR REFRESH STREAMING TABLE gold.dim_facility
COMMENT 'Facility dimension, SCD Type 2.';

CREATE FLOW dim_facility_scd2 AS AUTO CDC INTO gold.dim_facility
FROM STREAM(silver.organizations_cdc)
KEYS (facility_id)
SEQUENCE BY effective_ts
STORED AS SCD TYPE 2;

CREATE OR REFRESH MATERIALIZED VIEW gold.fct_nemt_rides
COMMENT 'One row per NEMT ride with on-time flag and appointment outcome. RESTRICTED (contains patient_id).'
CLUSTER BY (pu_location_id, appointment_ts)
TBLPROPERTIES ('quality' = 'gold')
AS SELECT
  r.ride_id, r.patient_id, r.encounter_id, r.facility_id,
  r.pu_location_id, r.do_location_id,
  p.borough AS patient_borough,
  r.appointment_ts, r.scheduled_pickup_ts, r.actual_pickup_ts, r.dropoff_ts, r.vendor,
  r.minutes_late,
  r.minutes_late <= 0                     AS on_time,
  e.status = 'no_show'                    AS missed_appointment,
  date_trunc('MONTH', r.appointment_ts)   AS appointment_month
FROM silver.nemt_rides r
JOIN silver.encounters e USING (encounter_id)
JOIN bronze.patients_raw p ON p.Id = r.patient_id;
-- Joins bronze (unmasked, unfiltered) on purpose: the pipeline owner is the health team, and
-- gold must contain every ride regardless of who triggers the refresh.
