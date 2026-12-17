# Phased build plan

Each phase ends with something you can **demo in under five minutes**. Phases 0 to 6 run on Databricks Free Edition. Phase 7 needs a paid trial.

| Phase | Theme | Est. effort | Free Edition? |
|---|---|---|---|
| 0 | Foundations: repo, docs, CI, workspace setup | 1 evening | Yes |
| 1 | Mobility ingestion + medallion ETL | 2 evenings | Yes |
| 2 | Health domain + PHI governance | 2 evenings | Yes |
| 3 | Data products, ABAC, sharing | 1–2 evenings | Yes (Delta Sharing to verify) |
| 4 | Serving: Lakebase + Databricks App | 2 evenings | Yes (1 Lakebase project, 3 apps) |
| 5 | BI + AI: dashboard, Genie, late-arrival model | 1–2 evenings | Yes (no GPU) |
| 6 | Operate: CI/CD to prod, audit, cost, runbooks | 1 evening | Yes (system tables to verify) |
| 7 | Enterprise stretch: multi-workspace, account Terraform, clean rooms | 2 evenings | **Trial only** |

---

## Phase 0: Foundations
**Build**
- [x] Repo structure, design doc, ADRs, this plan
- [x] GitHub Pages site (MkDocs Material)
- [x] CI: lint, unit tests, `databricks bundle validate`
- [x] Sign up for Databricks Free Edition ([setup guide](../setup/free-edition.md))
- [x] Create groups (workspace UI)
- [x] GitHub secrets for CI deploys (service principal instead of a personal token)
- [x] `terraform apply` (or run `governance/sql/01_catalogs.sql`) to create catalogs, schemas and volumes

**Demo:** the docs site, the ADRs, and a green CI run.

## Phase 1: Mobility ETL
**Build**
- [x] `src/ingestion/ingest_tlc.py`: download TLC parquet into `mobility_dev.landing.raw` (fallback to `samples.nyctaxi.trips`)
- [x] `src/pipelines/mobility/`: bronze (Auto Loader), silver (expectations, dedupe), gold (`dim_zone` SCD2, hourly facts, travel time matrix)
- [x] Liquid clustering on `silver.trips`
- [x] Job `daily_refresh` runs ingestion, then the pipeline

**Demo:** pipeline graph, expectation metrics in the event log, the SCD2 history for a changed zone, lineage from volume to gold.

## Phase 2: Health domain + PHI governance
**Build**
- [x] Generate synthetic health data into `health_dev.landing.raw` (`load_health.py`)
- [x] `src/pipelines/health/`: bronze to gold, `dim_facility` SCD2, `fct_nemt_rides` with on-time flag
- [x] Tags on every PHI column (`governance/sql/03_tags.sql`)
- [x] Column masks and borough row filters (`04_masks.sql`, `05_row_filters.sql`)

**Demo:** query `silver.patients` as yourself, then impersonate an analyst (or remove yourself from `phi_readers`) and show masked names and filtered rows.

## Phase 3: Data products, ABAC and sharing
**Build**
- [x] `src/pipelines/exchange/`: `zone_access_metrics`, `nemt_on_time_by_zone` with k >= 11 fail-mode expectation
- [x] Data contracts in YAML, validated in CI
- [x] ABAC policies (`governance/abac/policies.sql`) replacing per-table masks
- [x] Delta Sharing share for the exchange products (recipient needs external sharing enabled on the metastore; kept internal on purpose)

**Demo:** add a new table with a tagged column and show it is masked automatically. Break the k-anonymity rule and show the pipeline refuses to publish.

## Phase 4: Serving with Lakebase
**Build**
- [x] Lakebase project, plus synced tables from `health_dev.gold.fct_nemt_rides` and `exchange` products
- [x] `apps/access-ops`: Streamlit app reading Lakebase, writing coordinator notes back
- [x] Bundle resource for the app

**Demo:** look up a patient's upcoming rides in the app, add a note, and show the note queried back in the lakehouse.

## Phase 5: BI and AI
**Build**
- [x] AI/BI dashboard "NYC Care Access" (bundle-managed `.lvdash.json`)
- [x] Genie space with instructions, sample questions and trusted SQL
- [x] Late-arrival classifier (scikit-learn), logged with MLflow and registered in UC (`health_dev.ml.nemt_late_model`, alias `champion`), job `train_late_model`

**Demo:** ask Genie "which Bronx zones have the worst on-time rate in winter?", then show the model's lineage back to the feature table.

## Phase 6: Operate
**Build**
- [x] `prod` target deployed and run (`*_prod` catalogs, governance + ABAC, daily_refresh_prod green)
- [x] `deploy.yml`: on merge to `main`, deploy the bundle to the `prod` target as the `github-deploy` service principal (OAuth M2M), then run `apply_governance`
- [x] Audit views: PHI access log and exchange lineage (`ops/sql/`)
- [x] Cost view by `data_domain` tag
- [x] [Runbook](../setup/runbook.md): backfill, reprocess a bad file, rotate secrets, PHI incident

**Demo:** a merged PR flowing to prod, plus the audit view showing who read PHI today.

## Phase 7: Enterprise stretch (trial)
- [x] Separate dev and prod workspaces, workspace-catalog bindings: Terraform written and validated ([`terraform/account`](https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/terraform/account), `bind_to_workspace_id`); apply needs a trial
- [x] Account-level Terraform: metastore assignment, groups, per-environment deploy service principals (validated in CI)
- [ ] Clean room with a "payer" partner for overlap analysis without sharing rows
- [x] Private networking and customer-managed keys: [ADR-0007](../adr/0007-enterprise-network-and-keys.md) with a diagram, plus Terraform
