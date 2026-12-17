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
- [ ] 3-minute screen recording of the demo linked from the README
- [ ] LinkedIn post: problem, architecture diagram, one governance insight, link
- [ ] Pin the repo on your GitHub profile
