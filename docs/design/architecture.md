# Design document: NYC Mobility & Health Access Lakehouse

| | |
|---|---|
| **Status** | Draft v1 |
| **Author** | Ravi |
| **Platform** | Databricks (Free Edition first, with trial-only stretch goals) |
| **Last updated** | 2026-12-16 |

## 1. Problem statement

A city health department wants to know: **"Can New Yorkers physically get to their medical care, and where is access failing?"**

Answering that needs two kinds of data that have very different risk:

| Domain | Data | Sensitivity | Owner |
|---|---|---|---|
| **Mobility** | NYC TLC yellow/green/FHV trip records, taxi zones, weather | Public / open | Transportation analytics team |
| **Health** | Synthetic patients, encounters, claims (Synthea) and non-emergency medical transport (NEMT) rides | PHI / HIPAA-style | Health data team |

The architecture has to let analysts combine them **without ever moving PHI out of the health domain**. That tension, between scale and openness on one side and strict privacy on the other, is the reason for most of the design choices below.

### Business questions the platform answers

1. Which taxi zones have the longest travel times to the nearest hospital or clinic, by time of day?
2. Which NEMT rides arrive late, and how does that correlate with traffic and weather?
3. Do missed appointments cluster in zones with poor mobility access?
4. What does the platform cost per domain, and who is reading PHI?

## 2. Goals and non-goals

**Goals**

- Show an end-to-end lakehouse: ingestion, medallion ETL, data quality, serving, BI, AI and operations.
- Show **Unity Catalog governance** as a first-class design concern: catalogs per domain and environment, tags, row filters, column masks, ABAC, lineage, audit and sharing.
- Show **domain-oriented design (data mesh lite)**: two producer domains publish governed data products into a shared `exchange` catalog.
- Show **operational maturity**: Infrastructure as Code, Asset Bundles, CI/CD, environment promotion, cost and audit observability.
- Run fully on **Databricks Free Edition**, with clearly marked stretch goals for a paid trial.

**Non-goals**

- Real PHI. Every health record is synthetic (Synthea plus our own generator).
- Production-grade SLAs. This is a reference architecture, sized for a free tier.
- Multi-cloud or multi-workspace deployment (described in ADRs, not built).

## 3. High-level architecture

```mermaid
flowchart LR
  subgraph Sources
    TLC[NYC TLC trip parquet]
    ZN[Taxi zone lookup]
    WX[Open-Meteo weather API]
    SYN[Synthea CSV export]
    GEN[NEMT ride generator]
  end

  subgraph Landing["UC Volumes (landing)"]
    VM[/mobility_dev.landing.raw/]
    VH[/health_dev.landing.raw/]
  end

  subgraph Mobility["Catalog: mobility_{env}"]
    MB[bronze] --> MS[silver] --> MG[gold]
  end

  subgraph Health["Catalog: health_{env} (PHI)"]
    HB[bronze] --> HS[silver] --> HG[gold]
  end

  subgraph Exchange["Catalog: exchange_{env} (data products)"]
    DP1[zone_access_metrics]
    DP2[nemt_on_time_by_zone]
  end

  TLC & ZN & WX --> VM --> MB
  SYN & GEN --> VH --> HB
  MG --> DP1
  HG -->|k-anonymised, zone-level| DP2
  MG --> DP2

  DP1 & DP2 --> DASH[AI/BI dashboard + Genie]
  HG -->|synced table| LB[(Lakebase Postgres)]
  LB --> APP[Databricks App: Access Ops]
  DP1 & DP2 --> SHARE[Delta Sharing recipient]

  subgraph Ops["Catalog: ops_{env}"]
    AUD[audit + lineage views]
    COST[cost views]
  end
  SYS[(system tables)] --> AUD & COST
```

### Layer responsibilities

| Layer | Purpose | Tech | Contract |
|---|---|---|---|
| **Landing** | Immutable raw files, exactly as received | UC Volumes | File format + folder convention `/<source>/<yyyy>/<mm>/` |
| **Bronze** | Raw rows plus ingestion metadata, schema-on-read, rescued data column | Lakeflow streaming tables + Auto Loader (`read_files`) | Append-only, never deleted except by retention policy |
| **Silver** | Typed, cleaned, deduplicated, conformed, with quality expectations | Lakeflow streaming tables and materialized views | One row per business entity or event; documented keys |
| **Gold** | Business aggregates and dimensional models (SCD2 where needed) | Materialized views | Stable column names, comments, owners and tags |
| **Exchange** | Cross-domain **data products**, privacy-safe | Materialized views + views | Versioned data contract (YAML), k-anonymity ≥ 11 for anything derived from PHI |
| **Serving** | Low-latency lookups for apps | Lakebase (Postgres) via synced tables | Read-only, refreshed from gold |

## 4. Data sources

| Source | Access | Volume (default) | Notes |
|---|---|---|---|
| NYC TLC Trip Records | Public parquet on the TLC CloudFront CDN | 3 months of yellow taxi (~9M rows) | Falls back to `samples.nyctaxi.trips` if outbound download is blocked |
| Taxi Zone Lookup + shapes | Public CSV | 265 zones | Drives the SCD2 zone dimension (we simulate boundary changes) |
| Weather | Open-Meteo historical API (no key) | Hourly, NYC | Optional enrichment |
| Synthea | Pre-generated sample CSV zip, or run Synthea locally | ~1k patients | Patients, encounters, claims, providers, organizations |
| NEMT rides | `src/ingestion/generate_nemt.py` | ~50k rides | Links synthetic patients to taxi zones and real trip-time distributions |

## 5. Unity Catalog design

### 5.1 Namespace layout

```
<domain>_<env>.<layer>.<object>

mobility_dev.bronze.yellow_trips_raw
mobility_dev.silver.trips
mobility_dev.gold.dim_zone            -- SCD2
mobility_dev.gold.fct_zone_hourly
health_dev.silver.patients            -- PHI, masked
health_dev.gold.fct_nemt_rides
exchange_dev.products.zone_access_metrics
ops_dev.audit.phi_access_log
```

Why **catalog per domain per environment**? It makes the catalog the unit of ownership, isolation and promotion. Grants, storage and workspace bindings attach at catalog level, so a domain team can own its catalog without touching anyone else's. See [ADR-0002](../adr/0002-catalog-per-domain-per-env.md).

### 5.2 Groups and roles

| Group | Purpose | Key privileges |
|---|---|---|
| `platform_admins` | Platform team | Owns catalogs, manages policies |
| `mobility_engineers` | Mobility domain producers | `ALL PRIVILEGES` on `mobility_*` |
| `health_engineers` | Health domain producers | `ALL PRIVILEGES` on `health_*`, member of `phi_readers` |
| `phi_readers` | Allowed to see unmasked PHI | Bypasses column masks |
| `care_coordinators` | Care coordinators | `SELECT` on health silver and gold, masked |
| `care_region_<borough>` | Borough scope for coordinators | Row filter limits patients to their borough |
| `analysts` | Consumers | `SELECT` on `exchange_*` and `mobility_*.gold` only |
| `auditors` | Compliance | `SELECT` on `ops_*` |

### 5.3 Governance controls

| Control | Where | How |
|---|---|---|
| **Classification tags** | Every table and sensitive column | `pii`, `phi`, `data_domain`, `data_owner`, `retention_days`, `quality_tier` |
| **Column masks** | `health_*.silver.patients` (name, SSN, DOB, address) | SQL UDFs in `governance.masks`; unmasked only for `phi_readers` |
| **Row filters** | Patient and ride tables | Borough-scoped via `care_region_*` group membership |
| **ABAC policies** | Catalog-level, driven by tags | One policy masks *every* column tagged `phi=direct_identifier`, so new tables are protected automatically |
| **Data products** | `exchange_*` | Only aggregates with k ≥ 11; enforced by an expectation that fails the pipeline |
| **Lineage** | Automatic | Unity Catalog lineage from source volume to dashboard |
| **Audit** | `system.access.audit` | `ops_*.audit.phi_access_log` view: who read PHI tables, when, from where |
| **Sharing** | Delta Sharing | Share `exchange` products with an external "research partner" recipient |

Full detail: [Governance model](governance.md).

## 6. Pipeline design

Two Lakeflow Declarative Pipelines, one per domain, plus an `exchange` pipeline. They are orchestrated by a single Lakeflow Job so they run in order on Free Edition, which allows only one active pipeline per type.

```mermaid
flowchart LR
  J[Job: daily_refresh] --> T1[ingest_tlc_files] --> P1[pipeline: mobility]
  J --> T2[generate_or_load_health] --> P2[pipeline: health]
  P1 & P2 --> P3[pipeline: exchange] --> T3[refresh_lakebase_sync] --> T4[publish_quality_report]
```

Key techniques on show:

- **Auto Loader** via `read_files` / `cloudFiles` with schema evolution and a `_rescued_data` column.
- **Expectations**: `warn`, `drop` and `fail` modes, chosen per rule (see [data model](data-model.md)).
- **SCD Type 2** zone and provider dimensions with `AUTO CDC ... STORED AS SCD TYPE 2`.
- **Liquid clustering** on large fact tables instead of hand-tuned partitioning.
- **Idempotent, incremental processing**: everything after bronze is a streaming table or a materialized view.

## 7. Serving and consumption

| Consumer | Surface | Backed by |
|---|---|---|
| Executives | AI/BI dashboard "NYC Care Access" | `exchange` products |
| Analysts | Genie space with curated instructions and trusted queries | `exchange` and `mobility.gold` |
| Care coordinators | Databricks App "Access Ops" (look up a patient's upcoming rides, see late-risk) | Lakebase synced table, row-filtered by borough |
| Research partner | Delta Sharing | `exchange` products |
| Data scientists | Late-arrival prediction model, registered in UC (stretch) | `health.gold` features |

## 8. Environments and deployment

| Environment | Catalogs | Deployed by | Trigger |
|---|---|---|---|
| `dev` | `*_dev` | Developer, `databricks bundle deploy -t dev` | Manual |
| `prod` | `*_prod` | GitHub Actions with a service principal | Merge to `main` |

On Free Edition both environments live in one workspace, separated by catalog. On a paid workspace, `prod` would be its own workspace bound to `*_prod` catalogs only (workspace-catalog binding). See [ADR-0005](../adr/0005-environments-on-one-workspace.md).

**Infrastructure as Code split**

- **Terraform** (`terraform/workspace`): long-lived, slow-changing platform objects such as catalogs, schemas, volumes and grants. On Free Edition, groups are created in the workspace UI because there is no account console.
- **Databricks Asset Bundles** (`databricks.yml`): fast-changing workload objects such as pipelines, jobs, apps and dashboards.

See [ADR-0004](../adr/0004-terraform-vs-asset-bundles.md).

## 9. Non-functional requirements

| NFR | Target | How |
|---|---|---|
| Freshness | Daily batch, with an optional 15-minute micro-batch stream for "live" demo | Triggered pipelines; continuous mode as stretch |
| Data quality | 100% of silver tables have expectations; failures visible in event log | Expectations + quality dashboard |
| Privacy | Zero direct identifiers outside `health_*`; k ≥ 11 in `exchange` | Masks, ABAC, fail-mode expectation |
| Cost | Fits Free Edition daily quota | Serverless, small data windows, scale-to-zero Lakebase |
| Recoverability | Rebuild any layer from landing | Bronze is append-only; Delta time travel; full-refresh supported |
| Auditability | Every PHI read attributable to a user | System tables audit view |

## 10. Risks and mitigations

| Risk | Mitigation |
|---|---|
| Free Edition blocks outbound downloads from the TLC CDN | Fallback to `samples.nyctaxi.trips`, or upload parquet to the volume by hand (documented) |
| Free Edition compute quota exhausted mid-demo | Small default date window; pre-run pipelines before interviews; demo from materialized results |
| ABAC syntax or availability changes | Classic row filters and column masks are implemented too; ABAC is an additive layer |
| System tables not enabled on Free Edition | Verified working on Free Edition (Dec 2026); audit views are still created defensively |

## 11. Phased delivery

See the [phased build plan](../plan/phases.md).

## 12. Decision records

- [ADR-0001 Medallion architecture with Lakeflow Declarative Pipelines](../adr/0001-medallion-with-lakeflow.md)
- [ADR-0002 Catalog per domain per environment](../adr/0002-catalog-per-domain-per-env.md)
- [ADR-0003 Privacy via data products, not shared PHI](../adr/0003-privacy-via-data-products.md)
- [ADR-0004 Terraform for platform, Asset Bundles for workloads](../adr/0004-terraform-vs-asset-bundles.md)
- [ADR-0005 Environments on one workspace (Free Edition)](../adr/0005-environments-on-one-workspace.md)
- [ADR-0006 Lakebase for operational serving](../adr/0006-lakebase-for-serving.md)
