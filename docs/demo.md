# Live demo hub

Every running piece of this project, one click away, mapped to the feature it proves.

!!! info "Who can open what"
    **Screenshots, code and docs** on this page are public.
    **Live links** (🔴) open the Databricks Free Edition workspace and need a workspace sign-in, so use them when you present from your own browser. Visitors without access can follow the screenshots.

## 3-minute video tour

<video controls preload="metadata" poster="../assets/demo/demo-poster.jpg" style="width:100%;border-radius:6px">
  <source src="../assets/demo/demo.mp4" type="video/mp4">
</video>

A captioned walkthrough of the 8 steps below. [Download the MP4](assets/demo/demo.mp4).

## Quick launch

| | Asset | What it proves | Code |
|---|---|---|---|
| 🔴 | [NYC Care Access dashboard][dash] | BI on governed, k-anonymous data products | [`dashboards/`][c-dash] |
| 🔴 | [Genie space: NYC Care Access][genie] | Natural-language analytics on the same products | [`genie/`][c-genie] |
| 🔴 | [Access Ops app][app] | Databricks App on Lakebase, per-user borough scope | [`apps/access-ops/`][c-app] |
| 🔴 | [Mobility pipeline (prod)][p-mob] | Lakeflow medallion: Auto Loader, expectations, SCD2 | [`src/pipelines/mobility/`][c-mob] |
| 🔴 | [Health pipeline (prod)][p-health] | PHI domain with masks, row filters, tag-driven ABAC | [`src/pipelines/health/`][c-health] |
| 🔴 | [Exchange pipeline (prod)][p-exch] | Data products with k ≥ 11 guardrails | [`src/pipelines/exchange/`][c-exch] |
| 🔴 | [ABAC policies on `health_prod.silver.patients`][abac] | One policy masks every `phi`-tagged column | [`governance/abac/`][c-abac] |
| 🔴 | [Lineage of `exchange_prod.products.zone_access_metrics`][lineage] | Provenance across catalogs | [`contracts/`][c-contracts] |
| 🔴 | [Late-pickup model in Unity Catalog][model] | MLflow 3 + UC model registry, `champion` alias | [`src/ml/`][c-ml] |
| 🔴 | [Delta Share `nyc_care_access_dev`][share] | Sharing products, not PHI (kept internal by choice) | [`governance/sql/20_sharing.sql`][c-share] |
| 🔴 | [Daily refresh job (prod)][j-daily] | Orchestration across three pipelines | [`resources/jobs.yml`][c-jobs] |
| 🔴 | [Lakebase project `access-ops`][lakebase] | Postgres OLTP with synced tables from Delta | [`lakebase/`][c-lakebase] |
| 🟢 | [GitHub Actions][gha] | CI (tests, lint, contracts), bundle deploy, docs site | [`.github/workflows/`][c-gha] |
| 🟢 | [Architecture](design/architecture.md) · [Governance](design/governance.md) · [ADRs](adr/index.md) | The design, and why | `docs/` |

## 10-minute demo, feature by feature

### 1. The question and the boundary (1 min)

Open the [architecture](design/architecture.md). Two domains, each in its own catalog per environment, and they meet only in the `exchange` catalog through zone-level products.

> "PHI never leaves the health catalog. Analysts only see k-anonymous data products, and the pipeline fails the build if an aggregate would leak."

### 2. Lakeflow medallion ETL (2 min)

![Mobility pipeline graph](assets/demo/pipeline-mobility.jpg)

[Open the mobility pipeline][p-mob]. Point at:

- **Auto Loader** sources on Unity Catalog volumes (parquet trips, CSV zones).
- **Expectations** on `trips` (8.4K dropped, 136K warned): drop vs warn vs fail is a design choice.
- **SCD Type 2** `dim_zone` built with `AUTO CDC` (`__START_AT`, `__END_AT`).
- **Materialized views** for gold, recomputed by the engine.

Scale: 9.4M trips in prod, 5-minute end-to-end refresh on serverless.

### 3. PHI governance: masks, row filters, ABAC (2 min)

![ABAC policies](assets/demo/abac-policies.jpg)

[Open the Policies tab][abac]. Two catalog-level policies mask **every** column tagged `phi=direct_identifier` or `phi=quasi_identifier`, with `phi_readers` and `health_engineers` exempted.

Live proof: run [`governance/abac/demo.sql`][c-abac-demo] to create a brand-new table, tag two columns, and watch them come back masked with no mask statement.

> **War story:** the catalog-level mask also applied to the pipeline's own read of bronze, so the SSN expectation failed. The fix was to exempt the pipeline's run-as identity (`health_engineers`). In production that is a service principal. See the [governance doc](design/governance.md).

### 4. Data products and lineage (1 min)

![Lineage graph](assets/demo/lineage.png)

[Open the lineage graph][lineage]. `zone_access_metrics` traces back through `mobility_prod.gold.dim_zone` to the silver CDC feed. Tags travel with it (`data_domain: mobility`, `quality_tier: certified`). The YAML [data contracts][c-contracts] are validated in CI.

### 5. Analytics: dashboard and Genie (2 min)

![Dashboard](assets/demo/dashboard.jpg)

[Open the dashboard][dash]: 173 zones, 11.7 average minutes to care, 6.46K NEMT rides, 72% on time. This screenshot predates the [minimum ride count](five-rides.md), which leaves out zones with fewer than 30 taxi trips.

![Genie](assets/demo/genie.jpg)

[Open Genie][genie] and click a sample question, for example *"Which 10 taxi zones have the longest travel time to the nearest healthcare facility?"*

!!! warning "The answer in this screenshot is wrong, and that is the point"
    Genie puts Bellerose, Queens first at 99 minutes. That number rested on **five taxi rides**. See [the five-ride answer](five-rides.md) for what happened and what changed. The video tour was recorded before the fix.

Genie only sees the exchange products and mobility gold, never PHI.

### 6. Lakebase and the Access Ops app (1 min)

![Access Ops app](assets/demo/access-ops-app.png)

[Open the app][app]. A care coordinator sees today's NEMT rides for **their** borough only, and can write notes back to Postgres.

- Rides and zone metrics are **synced tables** from Delta into Lakebase.
- Unity Catalog row filters do **not** travel to Postgres, so the app derives the borough scope from the signed-in user's groups (`care_region_bronx`) and fails closed. Expand *"How was my scope decided?"* to show it.

### 7. ML: late-pickup model (30 s)

[Open the model][model]. `health_<env>.ml.nemt_late_model` is a gradient-boosted classifier that predicts whether a NEMT pickup will be late, using vendor, hour, borough and zone-pair travel-time features. It is registered in Unity Catalog with the `champion` alias, and retrained by the [`regenerate_health` job][j-regen].

![Model in Unity Catalog](assets/demo/model.jpg)

| Metric (dev, version 3) | Value |
|---|---|
| Training rows | 32,296 rides |
| Late base rate | 34.6% |
| Test ROC AUC | 0.66 (was 0.52 when lateness was pure noise) |
| Test average precision | 0.49 vs 0.35 baseline |

> "The first model scored AUC 0.52. That told me the synthetic data had no signal, not that the model was bad. I added vendor and rush-hour delay drivers to the generator, rebuilt the domain end to end with one job, and the same model reached 0.66."

### 8. Platform: CI/CD, environments, audit (30 s)

- [GitHub Actions][gha]: unit tests, ruff, contract validation, then `databricks bundle deploy`.
- One bundle, two targets: dev (source-linked, prefixed) and prod (`*_prod` catalogs, shared root path).
- Audit and cost views on system tables: `ops_dev.audit.phi_access_log`, `ops_dev.cost.usage_by_domain` ([`ops/sql/`][c-ops]).

## Before you present

- [ ] Sign in to the workspace in the browser you will share.
- [ ] Open the dashboard once to warm up the SQL warehouse (first query takes ~10 s).
- [ ] Open the app. If it shows *stopped*, start it from **Compute → Apps → access-ops-dev**.
- [ ] Keep this page open as your launcher.

## All environments

| Resource | dev | prod |
|---|---|---|
| Daily refresh job | [dev][j-daily-dev] | [prod][j-daily] |
| Rebuild health + retrain | [dev][j-regen] | [prod][j-regen-prod] |
| Mobility pipeline | [dev][p-mob-dev] | [prod][p-mob] |
| Health pipeline | [dev][p-health-dev] | [prod][p-health] |
| Exchange pipeline | [dev][p-exch-dev] | [prod][p-exch] |
| Catalogs | [`mobility_dev`][cat-mob-dev] · [`health_dev`][cat-health-dev] · [`exchange_dev`][cat-exch-dev] | [`mobility_prod`][cat-mob] · [`health_prod`][cat-health] · [`exchange_prod`][cat-exch] |
| Dashboard | [dev][dash] | [prod][dash-prod] |
| App, Genie, Lakebase | dev only | n/a (Free Edition limits) |

<!-- Workspace links -->
[dash]: https://dbc-cfd16dd7-5481.cloud.databricks.com/dashboardsv3/01f1f9d17e3b12e2a75a3d6e35b9aeec/published?o=7474660579704737
[dash-prod]: https://dbc-cfd16dd7-5481.cloud.databricks.com/dashboardsv3/01f1f9d3c47c12fb9b24bd5024d934d3/published?o=7474660579704737
[genie]: https://dbc-cfd16dd7-5481.cloud.databricks.com/genie/rooms/01f1f9d207b91257bd4b8f419a39e495?o=7474660579704737
[app]: https://access-ops-dev-7474660579704737.aws.databricksapps.com/
[p-mob]: https://dbc-cfd16dd7-5481.cloud.databricks.com/pipelines/448ce704-c2a0-448e-98be-46363ec7eca5?o=7474660579704737
[p-health]: https://dbc-cfd16dd7-5481.cloud.databricks.com/pipelines/af9a8aca-4b4b-4bb3-90fa-533d784adcb2?o=7474660579704737
[p-exch]: https://dbc-cfd16dd7-5481.cloud.databricks.com/pipelines/43237222-11cc-4522-9457-7105304b6398?o=7474660579704737
[p-mob-dev]: https://dbc-cfd16dd7-5481.cloud.databricks.com/pipelines/4d6afbf4-f671-4dd9-9128-050b6416e904?o=7474660579704737
[p-health-dev]: https://dbc-cfd16dd7-5481.cloud.databricks.com/pipelines/b2b81777-57de-498a-8aea-be0e07c5280b?o=7474660579704737
[p-exch-dev]: https://dbc-cfd16dd7-5481.cloud.databricks.com/pipelines/ec9ae585-9db3-4d97-86e5-4a4e82cd4143?o=7474660579704737
[j-daily]: https://dbc-cfd16dd7-5481.cloud.databricks.com/jobs/585481394592849?o=7474660579704737
[j-daily-dev]: https://dbc-cfd16dd7-5481.cloud.databricks.com/jobs/351622547338113?o=7474660579704737
[j-regen]: https://dbc-cfd16dd7-5481.cloud.databricks.com/jobs/321144882660084?o=7474660579704737
[j-regen-prod]: https://dbc-cfd16dd7-5481.cloud.databricks.com/jobs/438651417002661?o=7474660579704737
[abac]: https://dbc-cfd16dd7-5481.cloud.databricks.com/explore/data/health_prod/silver/patients?o=7474660579704737&activeTab=policies
[lineage]: https://dbc-cfd16dd7-5481.cloud.databricks.com/explore/data/exchange_prod/products/zone_access_metrics?o=7474660579704737&activeTab=lineage
[model]: https://dbc-cfd16dd7-5481.cloud.databricks.com/explore/data/models/health_dev/ml/nemt_late_model?o=7474660579704737
[share]: https://dbc-cfd16dd7-5481.cloud.databricks.com/explore/sharing/shares/nyc_care_access_dev?o=7474660579704737
[lakebase]: https://dbc-cfd16dd7-5481.cloud.databricks.com/lakebase/projects/b3a4a9c6-1a2d-44e7-b45e-6360149cae57?o=7474660579704737
[cat-mob]: https://dbc-cfd16dd7-5481.cloud.databricks.com/explore/data/mobility_prod?o=7474660579704737
[cat-health]: https://dbc-cfd16dd7-5481.cloud.databricks.com/explore/data/health_prod?o=7474660579704737
[cat-exch]: https://dbc-cfd16dd7-5481.cloud.databricks.com/explore/data/exchange_prod?o=7474660579704737
[cat-mob-dev]: https://dbc-cfd16dd7-5481.cloud.databricks.com/explore/data/mobility_dev?o=7474660579704737
[cat-health-dev]: https://dbc-cfd16dd7-5481.cloud.databricks.com/explore/data/health_dev?o=7474660579704737
[cat-exch-dev]: https://dbc-cfd16dd7-5481.cloud.databricks.com/explore/data/exchange_dev?o=7474660579704737
<!-- Public links -->
[gha]: https://github.com/ravirs/nyc-mobility-health-lakehouse/actions
[c-dash]: https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/dashboards
[c-genie]: https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/genie
[c-app]: https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/apps/access-ops
[c-mob]: https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/src/pipelines/mobility
[c-health]: https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/src/pipelines/health
[c-exch]: https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/src/pipelines/exchange
[c-abac]: https://github.com/ravirs/nyc-mobility-health-lakehouse/blob/main/governance/abac/policies.sql
[c-abac-demo]: https://github.com/ravirs/nyc-mobility-health-lakehouse/blob/main/governance/abac/demo.sql
[c-contracts]: https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/contracts
[c-ml]: https://github.com/ravirs/nyc-mobility-health-lakehouse/blob/main/src/ml/train_late_model.py
[c-share]: https://github.com/ravirs/nyc-mobility-health-lakehouse/blob/main/governance/sql/20_sharing.sql
[c-jobs]: https://github.com/ravirs/nyc-mobility-health-lakehouse/blob/main/resources/jobs.yml
[c-lakebase]: https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/lakebase
[c-gha]: https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/.github/workflows
[c-ops]: https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/ops/sql
