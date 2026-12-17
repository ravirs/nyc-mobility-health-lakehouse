# Interview kit

## The 60-second pitch
> "I built a governed lakehouse that answers one question for a city health department: *can people get to their medical care?* It joins 9 million public taxi trips with synthetic patient and medical-transport data. The interesting part isn't the ETL, it's the boundary: PHI never leaves the health catalog. Analysts only see k-anonymous, zone-level data products, and that rule is enforced by the pipeline itself, so a bad aggregate fails the build instead of leaking. Everything (catalogs, grants, masks, pipelines, the app) is deployed from Git through CI."

## 10-minute demo script
Use the [Live demo hub](../demo.md) as your launcher: it has one link per step below, plus screenshots and talking points.

| Minute | Show | Point to make |
|---|---|---|
| 0–1 | Architecture diagram (docs site) | Domains, catalogs, the exchange boundary |
| 1–3 | Mobility pipeline graph + event log | Auto Loader, expectations (drop vs warn vs fail), SCD2 history for zone 4 |
| 3–5 | `SELECT * FROM health_dev.silver.patients` as yourself, then as an analyst | Column masks, row filter by borough, both defined in code |
| 5–6 | Add a new table with a `phi=direct_identifier` column | ABAC masks it with no new grant or mask statement |
| 6–7 | Lineage graph of `exchange_dev.products.nemt_on_time_by_zone` | Provenance down to the landing volume |
| 7–8 | Access Ops app on Lakebase | OLTP serving, write-back, and the governance gap you closed in the app |
| 8–9 | GitHub: PR → CI → deploy | IaC split (Terraform vs bundles), environments |
| 9–10 | `ops_dev.audit.phi_access_log` and cost by domain | "Who read PHI today?" in one query |

## 3-minute screen recording script

Record at 1080p with the [Live demo hub](../demo.md) open in one tab and everything else pre-loaded and warmed up. Narrate in the first person. Each line below is roughly what you say while the screen shows that view.

| Time | Screen | Say |
|---|---|---|
| 0:00–0:15 | Docs home, architecture diagram | "Can New Yorkers get to their medical care? I built a governed Databricks lakehouse to answer that, joining 9 million taxi trips with synthetic patient transport data." |
| 0:15–0:40 | Mobility pipeline graph (prod) | "Lakeflow pipelines: Auto Loader into bronze, expectations that drop or warn, an SCD2 zone dimension, and gold as materialized views. Prod refreshes end to end in five minutes on serverless." |
| 0:40–1:10 | Policies tab on `health_prod.silver.patients` | "PHI stays in the health catalog. Two ABAC policies mask every column tagged as an identifier, on any table, new ones included. Fun fact: the first run masked the pipeline's own read and broke the build, so the run-as identity is now an explicit exemption." |
| 1:10–1:30 | Lineage graph of `zone_access_metrics` | "Domains meet only through k-anonymous data products in an exchange catalog. The pipeline refuses to publish a cell under k = 11, and contracts are checked in CI." |
| 1:30–2:00 | Dashboard, then Genie answering the top-10 zones question | "Analysts get a dashboard and a Genie space on the products, never the PHI. Bellerose, Queens is 99 minutes from care." |
| 2:00–2:25 | Access Ops app, expand "How was my scope decided?" | "Coordinators use a Databricks App on Lakebase Postgres. Unity Catalog row filters don't travel to Postgres, so the app derives the borough from the user's groups and fails closed." |
| 2:25–2:45 | Model version 3 in Unity Catalog | "A late-pickup model in the UC registry. AUC 0.52 at first told me the synthetic data had no signal, so I fixed the generator, not the model." |
| 2:45–3:00 | GitHub Actions: CI + Deploy green, ADR-0007 | "Everything deploys from Git. Merges go to prod as a service principal. The enterprise target, with PrivateLink, customer keys and a workspace per environment, is designed and in validated Terraform." |

## Questions to expect, and the answer in this repo

**Why a catalog per domain and environment, not a schema?**
Catalogs carry ownership, storage location, workspace bindings and ABAC scope. See ADR-0002.

**How would this scale to 50 domains and 10,000 tables?**
Tag-driven ABAC policies instead of per-table masks, data contracts in CI, Terraform modules per domain, and system-table audit. Platform team owns the paved road; domains own their catalogs.

**What breaks first at 100x data?**
`silver.trips` dedupe state and the zone-pair matrix. Liquid clustering is in place; next steps are a tighter watermark, incremental refresh of the matrix and moving to continuous mode for the stream.

**How do you handle late-arriving or corrected data?**
Bronze is append-only, silver dedupes within a watermark, gold is materialized views that recompute incrementally, and SCD2 handles dimension corrections by sequence.

**What would you change for a real HIPAA workload?**
Separate prod workspace with private networking and customer-managed keys, a BAA, compliance security profile, SCIM-provisioned groups, service-principal-only prod writes, audit log delivery to a SIEM, and clean rooms for partner overlap analysis. All in Phase 7 and ADR-0005.

**Why Lakebase rather than querying the warehouse from the app?**
Point lookups and transactional writes at high concurrency. See ADR-0006, including the row-filter gap.

**Why Lakeflow Declarative Pipelines instead of dbt?**
Streaming plus batch in one model, expectations, SCD2 and the event log built in. dbt remains a fine choice for SQL-only teams. See ADR-0001.

**How do you control cost?**
Serverless with small windows, `data_domain` tags on every job and pipeline, the cost-by-domain view, and materialized views that refresh incrementally.

## Public portfolio checklist
- [x] Docs site live on GitHub Pages, with a [Live demo hub](../demo.md)
- [x] 3-minute captioned video tour, linked from the README and the [demo hub](../demo.md) (add a voiceover with the script above if you like)
- [ ] LinkedIn post: problem, architecture diagram, one governance insight, link
- [ ] Pin the repo on your GitHub profile
