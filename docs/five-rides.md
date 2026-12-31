# The five-ride answer

Ask Genie *"Which 10 taxi zones have the longest travel time to the nearest healthcare facility?"* and it put Bellerose, Queens first, at 99 minutes. The median was right. The answer rested on five taxi rides.

![Genie's ten zones and the number of taxi rides behind each one](assets/demo/five-rides.png)

Bellerose had 337 taxi trips in the three months, after cleaning. The table kept a route only if it ended in a zone with a synthetic clinic and had at least five trips in the same hour of the day. One combination qualified: five taxis that left between 8 and 9 am, on five different dates, for Kips Bay, Manhattan. Their median was 99 minutes, and one recorded zero miles. The records say where those trips ended. They don't say why anyone took them.

## How it got through

- The travel-time table needed only 5 trips per zone pair and hour. Bellerose had exactly 5.
- The column is called `minutes_to_nearest_facility`. For Bellerose it measured how long five taxis took to reach Kips Bay.
- The table description given to Genie said "from 9.4M real NYC TLC trips". That was true of the table, not of that row.
- The trip count was in the same table (`observed_trips`), but nothing used it.

The same number also reached the dashboard and a synced Lakebase table.

## What changed

| Where | Change |
|---|---|
| `src/pipelines/exchange/` | A zone with fewer than 30 trips is not published, and an expectation fails the update if one slips through |
| `contracts/zone_access_metrics.yml` | The minimum is part of the contract, and CI checks that the pipeline uses the same number |
| `genie/space.json` | Genie is told what the minutes measure and to show the trip count beside them |
| `dashboards/` | The hardest-to-reach chart shows the trip count in each label |

Re-running the product query on the same three months of public taxi data takes it from 173 zones to 118. Eight of Genie's original ten disappear, including Bellerose.

## What this does not fix

- 30 is a judgement call. It removes the worst cases and does not make 33 trips strong evidence.
- The metric still measures where taxis go, not where care is.
- Facility locations are synthetic, so none of this is a finding about real access to care.
