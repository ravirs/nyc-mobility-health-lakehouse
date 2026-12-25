-- Exchange data products: the ONLY way analysts and partners see health-derived data (ADR-0003).
-- Rules: zone-level grain, no patient identifiers, cells with fewer than k patients are suppressed,
-- and a fail-mode expectation guarantees it even if the suppression logic regresses.
-- The same applies to evidence: a zone backed by fewer than min_zone_trips taxi trips is not published,
-- because a median of five rides looks as certain as a median of five thousand (docs/five-rides.md).

CREATE OR REFRESH MATERIALIZED VIEW products.zone_access_metrics (
  CONSTRAINT has_zone EXPECT (pu_location_id IS NOT NULL) ON VIOLATION FAIL UPDATE,
  CONSTRAINT enough_trips EXPECT (zone_observed_trips >= ${min_zone_trips}) ON VIOLATION FAIL UPDATE
)
COMMENT 'Data product: travel time from each taxi zone to the nearest healthcare facility, by hour of day, measured from observed taxi trips. Facilities are synthetic. Zones with too few trips are suppressed; zone_observed_trips says how many trips back each zone. Contract: contracts/zone_access_metrics.yml'
TBLPROPERTIES ('quality' = 'certified', 'contract_version' = '1.1.0')
AS
WITH facility_zones AS (
  SELECT DISTINCT location_id FROM ${health_catalog}.gold.dim_facility WHERE __END_AT IS NULL
),
to_facility AS (
  SELECT t.pu_location_id, t.hour_of_day, t.do_location_id, t.median_duration_min, t.p90_duration_min, t.trips
  FROM ${mobility_catalog}.gold.fct_zone_pair_travel_time t
  JOIN facility_zones f ON f.location_id = t.do_location_id
),
by_hour AS (
  SELECT
    z.location_id                                  AS pu_location_id,
    z.borough,
    z.zone_name,
    a.hour_of_day,
    min(a.median_duration_min)                     AS minutes_to_nearest_facility,
    min_by(a.do_location_id, a.median_duration_min) AS nearest_facility_zone_id,
    min(a.p90_duration_min)                        AS p90_minutes_to_nearest_facility,
    sum(a.trips)                                   AS observed_trips
  FROM to_facility a
  JOIN ${mobility_catalog}.gold.dim_zone z ON z.location_id = a.pu_location_id AND z.__END_AT IS NULL
  GROUP BY ALL
),
with_support AS (
  SELECT *, sum(observed_trips) OVER (PARTITION BY pu_location_id) AS zone_observed_trips
  FROM by_hour
)
SELECT * FROM with_support
WHERE zone_observed_trips >= ${min_zone_trips};

CREATE OR REFRESH MATERIALIZED VIEW products.nemt_on_time_by_zone (
  CONSTRAINT k_anonymity EXPECT (patient_count >= ${k_threshold}) ON VIOLATION FAIL UPDATE
)
COMMENT 'Data product: NEMT punctuality and missed appointments by pickup zone and month. Cells with fewer than k patients suppressed. Contract: contracts/nemt_on_time_by_zone.yml'
TBLPROPERTIES ('quality' = 'certified', 'contract_version' = '1.0.0')
AS SELECT
  r.pu_location_id,
  r.patient_borough                                      AS borough,
  r.appointment_month,
  count(DISTINCT r.patient_id)                           AS patient_count,
  count(*)                                               AS rides,
  round(avg(CASE WHEN r.on_time THEN 1.0 ELSE 0.0 END), 4)            AS on_time_rate,
  round(avg(CASE WHEN r.missed_appointment THEN 1.0 ELSE 0.0 END), 4) AS missed_appointment_rate,
  percentile_approx(r.minutes_late, 0.5)                 AS median_minutes_late
FROM ${health_catalog}.gold.fct_nemt_rides r
GROUP BY ALL
HAVING count(DISTINCT r.patient_id) >= ${k_threshold};
