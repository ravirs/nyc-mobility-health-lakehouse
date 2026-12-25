# Data model

## Mobility domain (`mobility_<env>`)

| Table | Layer | Type | Grain | Key |
|---|---|---|---|---|
| `bronze.yellow_trips_raw` | bronze | streaming table | one raw trip row | none (append-only) |
| `bronze.taxi_zones_raw` | bronze | streaming table | one raw zone row | none |
| `silver.trips` | silver | streaming table | one valid trip | `trip_id` (hash of vendor, pickup ts, dropoff ts, PU/DO zone) |
| `silver.zones_cdc` | silver | streaming table | zone change feed | `location_id`, `effective_ts` |
| `gold.dim_zone` | gold | SCD2 streaming table | zone version | `location_id`, `__START_AT` |
| `gold.fct_zone_hourly` | gold | materialized view | zone x hour | `pu_location_id`, `hour_ts` |
| `gold.fct_zone_pair_travel_time` | gold | materialized view | PU zone x DO zone x hour of day | composite |

### Expectations on `silver.trips`

| Rule | Mode | Why |
|---|---|---|
| `pickup_ts < dropoff_ts` | drop | Impossible trip |
| `trip_distance BETWEEN 0 AND 200` | drop | GPS glitches |
| `fare_amount >= 0` | warn | Refunds exist, but we want to see the rate |
| `pu_location_id BETWEEN 1 AND 265` | drop | Unknown zones |
| `duration_min <= 360` | drop | Meter left running |
| `_rescued_data IS NULL` | warn | Schema drift signal |

## Health domain (`health_<env>`)

| Table | Layer | Grain | Sensitivity |
|---|---|---|---|
| `bronze.patients_raw`, `encounters_raw`, `claims_raw`, `organizations_raw`, `nemt_rides_raw` | bronze | raw rows | restricted |
| `silver.patients` | silver | patient | restricted, masked, row-filtered |
| `silver.encounters` | silver | encounter | restricted |
| `silver.nemt_rides` | silver | ride | restricted, row-filtered |
| `gold.dim_facility` | gold | facility version (SCD2) | internal |
| `gold.fct_nemt_rides` | gold | ride with on-time flag, zone, facility | restricted |
| `gold.fct_missed_appointments` (Phase 5) | gold | encounter no-show | restricted |

## Exchange domain (`exchange_<env>.products`)

| Product | Grain | Contract |
|---|---|---|
| `zone_access_metrics` | zone x hour of day | median and p90 travel time from zone to nearest facility, trip volume, **suppressed when a zone has fewer than 30 trips** |
| `nemt_on_time_by_zone` | zone x month | rides, on-time %, missed appointment %, **suppressed when patient_count < 11** |

## Star schema (gold)

```mermaid
erDiagram
  dim_zone ||--o{ fct_zone_hourly : pu_location_id
  dim_zone ||--o{ fct_nemt_rides : pu_location_id
  dim_facility ||--o{ fct_nemt_rides : facility_id
  fct_nemt_rides }o--|| patients : patient_id
  dim_zone ||--o{ fct_zone_pair_travel_time : pu_location_id
```
