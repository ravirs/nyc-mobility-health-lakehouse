# NYC Mobility & Health Access Lakehouse

**Can New Yorkers physically get to their medical care, and where is access failing?**

This project is a reference architecture for a governed Databricks lakehouse. It combines **public NYC taxi data** (the mobility domain) with **synthetic patient and medical-transport data** (the health domain, treated as PHI). The two domains meet only through privacy-safe **data products**.

```mermaid
flowchart LR
  A[Open data<br/>NYC TLC trips] --> M[mobility catalog<br/>bronze → silver → gold]
  B[Synthetic PHI<br/>patients · rides] --> H[health catalog<br/>masked · row-filtered]
  M --> X[exchange catalog<br/>k-anonymous data products]
  H --> X
  X --> D[Dashboards · Genie · Delta Sharing]
  H --> L[(Lakebase)] --> APP[Access Ops app]
```

## What it demonstrates

| Capability | Where |
|---|---|
| Medallion ETL with Lakeflow Declarative Pipelines, Auto Loader and expectations | `src/pipelines/` |
| SCD Type 2 dimensions with `AUTO CDC` | `gold.dim_zone`, `gold.dim_facility` |
| Unity Catalog: catalog-per-domain, tags, column masks, row filters, ABAC | `governance/` |
| Data mesh lite: domain ownership, data contracts, k-anonymity guardrails | `src/pipelines/exchange/` |
| Operational serving with Lakebase and a Databricks App | `lakebase/`, `apps/access-ops/` |
| Infrastructure as Code (Terraform + Asset Bundles) and CI/CD | `terraform/`, `databricks.yml`, `.github/workflows/` |
| Audit, lineage and cost observability from system tables | `ops/` |
| Architecture decision records | [ADRs](adr/index.md) |

## Start here

!!! tip "Presenting? Open the [Live demo hub](demo.md)"
    Every app, dashboard, pipeline and governance control, with screenshots and the code behind it.

1. Read the [architecture](design/architecture.md) and the [governance model](design/governance.md).
2. Follow the [Free Edition setup guide](setup/free-edition.md).
3. Work through the [phased build plan](plan/phases.md).
4. Use the [interview kit](interview/talk-track.md) to present it.

!!! note "All health data is synthetic"
    No real patient data is used anywhere in this project. Synthetic SSNs use the 999 prefix, which is never issued.
