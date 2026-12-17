# Setup: Databricks Free Edition

Free Edition is free, permanent and needs no credit card. It covers everything up to Phase 6. Limits that shape this design (per the [Free Edition limitations page](https://docs.databricks.com/aws/en/getting-started/free-edition-limitations)):

| Limit | Impact on this project |
|---|---|
| Serverless compute only, with a daily quota | Keep the default 3-month data window; pre-run pipelines before a demo |
| One active pipeline per pipeline type | Domain pipelines run in sequence in `daily_refresh` |
| One 2X-Small SQL warehouse | Fine for dashboards and Genie |
| One Lakebase project, up to 3 Apps (auto-stop after 24h) | Exactly what Phase 4 needs; restart the app before a demo |
| Outbound internet limited to trusted domains | `ingest_tlc.py` falls back to `samples.nyctaxi.trips` if the TLC download is blocked |
| No account console, SSO/SCIM, clean rooms | Groups created in the workspace UI; clean rooms are Phase 7 (trial) |

## 1. Sign up
1. Go to [databricks.com/learn/free-edition](https://www.databricks.com/learn/free-edition) and sign up with Google, Microsoft or email.
2. Note your workspace URL (`https://dbc-xxxxxxxx-xxxx.cloud.databricks.com`).
3. Optional: verify with LinkedIn in account settings to raise some limits.

## 2. Create groups
Settings > Identity and access > Groups > **Add group**. Create:
`platform_admins`, `mobility_engineers`, `health_engineers`, `phi_readers`, `care_coordinators`, `analysts`, `auditors`, `care_region_bronx`, `care_region_brooklyn`, `care_region_manhattan`, `care_region_queens`, `care_region_staten_island`.

Add yourself to `platform_admins`, `mobility_engineers`, `health_engineers` and `phi_readers` to start. To demo masking, remove yourself from `phi_readers` and add yourself to `care_coordinators` and `care_region_bronx`.

!!! tip "Testing as another user"
    Invite a second email address (Settings > Identity and access > Users) and put it in `analysts`. Signing in as that user is the most convincing masking demo.

## 3. Local tools
```bash
# Databricks CLI (bundles)
curl -fsSL https://raw.githubusercontent.com/databricks/setup-cli/main/install.sh | sh
databricks auth login --host https://dbc-xxxxxxxx-xxxx.cloud.databricks.com

# Optional: Terraform >= 1.6
```

## 4. Create catalogs, schemas, volumes and governance functions
Either:

- **Terraform:** `cd terraform/workspace && cp terraform.tfvars.example terraform.tfvars && terraform init && terraform apply`, then run the governance job with `skip_grants=true`, or
- **SQL only:** `databricks bundle deploy && databricks bundle run apply_governance` (runs `governance/sql/01–05`).

Use one or the other for grants: Terraform's `databricks_grants` is authoritative and will remove grants it does not know about.

## 5. Run the pipelines
```bash
databricks bundle deploy -t dev
databricks bundle run -t dev daily_refresh
```
This lands TLC data, runs the mobility pipeline, generates synthetic health data from the real travel times, runs the health and exchange pipelines, applies tags and builds the audit views.

## 6. Connect GitHub Actions
In the GitHub repo: Settings > Secrets and variables > Actions, add `DATABRICKS_HOST` and `DATABRICKS_TOKEN` (User settings > Developer > Access tokens). CI then validates the bundle on every PR, and `deploy.yml` deploys `dev` on merge. Create a `prod` environment with required reviewers to gate production deploys.

## Paid trial (Phase 7 only)
A 14-day trial on AWS, Azure or GCP unlocks the account console, multiple workspaces, workspace-catalog bindings, SCIM, service principals at account level and clean rooms. Start it only when Phases 0–6 are done, so the trial clock is spent on the enterprise features.
