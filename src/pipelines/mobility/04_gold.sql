-- Gold: dimensional model and business aggregates for the mobility domain.

-- SCD Type 2 zone dimension: renamed zones keep their history (__START_AT / __END_AT).
CREATE OR REFRESH STREAMING TABLE gold.dim_zone
COMMENT 'Taxi zone dimension, SCD Type 2. Current rows have __END_AT IS NULL.'
TBLPROPERTIES ('quality' = 'gold');

CREATE FLOW dim_zone_scd2 AS AUTO CDC INTO gold.dim_zone
FROM STREAM(silver.zones_cdc)
KEYS (location_id)
SEQUENCE BY effective_ts
STORED AS SCD TYPE 2;

-- Hourly activity per pickup zone.
CREATE OR REFRESH MATERIALIZED VIEW gold.fct_zone_hourly
COMMENT 'Trips, revenue and median duration per pickup zone per hour.'
CLUSTER BY (pu_location_id, hour_ts)
TBLPROPERTIES ('quality' = 'gold')
AS SELECT
  pu_location_id,
  date_trunc('HOUR', pickup_ts)            AS hour_ts,
  count(*)                                 AS trips,
  sum(total_amount)                        AS revenue,
  percentile_approx(duration_min, 0.5)     AS median_duration_min,
  avg(trip_distance)                       AS avg_distance
FROM silver.trips
GROUP BY ALL;

-- Zone-to-zone travel time matrix by hour of day: the core input for "access to care".
CREATE OR REFRESH MATERIALIZED VIEW gold.fct_zone_pair_travel_time
COMMENT 'Median and p90 trip duration between zone pairs by hour of day (pairs with >= 5 trips).'
TBLPROPERTIES ('quality' = 'gold')
AS SELECT
  pu_location_id,
  do_location_id,
  hour(pickup_ts)                          AS hour_of_day,
  count(*)                                 AS trips,
  percentile_approx(duration_min, 0.5)     AS median_duration_min,
  percentile_approx(duration_min, 0.9)     AS p90_duration_min
FROM silver.trips
GROUP BY ALL
HAVING count(*) >= 5;
