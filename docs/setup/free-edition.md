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

The four other `care_region_*` groups are optional until you demo more boroughs.

Add yourself to `platform_admins`, `mobility_engineers`, `health_engineers` and `phi_readers` to start. To demo masking, remove yourself from `phi_readers` and add yourself to `care_coordinators` and `care_region_bronx`.

!!! tip "Testing as another user"
    Invite a second email address (Settings > Identity and access > Users) and put it in `analysts`. Signing in as that user is the most convincing masking demo.

## 3. Tools: no local install needed
The easiest path is the workspace itself: **Workspace > Create > Git folder** with this repo's URL, then open the Git folder's **Web Terminal**. It has the Databricks CLI already authenticated, so every `databricks bundle ...` command below works there as is.

Or, from your laptop:
```bash
# Databricks CLI (bundles)
curl -fsSL https://raw.githubusercontent.com/databricks/setup-cli/main/install.sh | sh
databricks auth login --host https://dbc-xxxxxxxx-xxxx.cloud.databricks.com

# Optional: Terraform >= 1.6
```

## 4. Create catalogs, schemas, volumes and governance functions
Pipelines can only be created once their catalogs exist, so the very first deploy is a two-step bootstrap:

```bash
databricks bundle deploy -t dev          # creates the governance job; pipelines fail with CATALOG_DOES_NOT_EXIST (expected)
databricks bundle run -t dev apply_governance
databricks bundle deploy -t dev          # now creates the 3 pipelines and the daily job
```

Alternatively create the catalogs with **Terraform** first (`cd terraform/workspace && cp terraform.tfvars.example terraform.tfvars && terraform init && terraform apply`) and run the governance job with `skip_grants=true`.

Use one or the other for grants: Terraform's `databricks_grants` is authoritative and will remove grants it does not know about.

## 5. Run the pipelines
```bash
databricks bundle run -t dev daily_refresh
```
First run on Free Edition takes about 10 minutes. Reference numbers from the first successful run (Jan–Mar 2024): 9.6M raw trips, 9.4M valid trips (8.4K dropped by expectations, 136K fare warnings), 241K zone-hour rows, 101K zone-pair travel-time cells, 2K synthetic patients, 32K NEMT rides, 102 k-anonymous zone-month cells.

!!! note "Source-linked deployments"
    Deploying from a workspace Git folder links the pipelines and jobs to the folder's files. After you push a change to GitHub, **Pull** in the Git folder and the next run picks it up, with no redeploy needed unless `databricks.yml` or `resources/` changed.
This lands TLC data, runs the mobility pipeline, generates synthetic health data from the real travel times, runs the health and exchange pipelines, applies tags and builds the audit views.

## 6. Connect GitHub Actions
Deploys run as a service principal (OAuth machine-to-machine), not as a person.

1. **Service principal:** Settings > Identity and access > Service principals > *Add* > new, named `github-deploy`, with admin access. Add it to `health_engineers`, so the ABAC exemption also covers anything it runs.
2. **Secret:** on the service principal, open **Secrets** > *Generate secret*. Copy it once.
3. **GitHub:** go to Settings > Secrets and variables > Actions > *New repository secret*, and add three secrets:
    - `DATABRICKS_HOST`: the workspace URL.
    - `DATABRICKS_CLIENT_ID`: the service principal's application ID.
    - `DATABRICKS_CLIENT_SECRET`: the secret from step 2.
4. **Optional:** under Settings > Environments > `prod`, add yourself as a required reviewer to gate production deploys.

Once set up, CI runs `bundle validate -t prod` on every push and PR, and `deploy.yml` deploys `prod` on every merge to `main` (docs-only changes are skipped). You can run it by hand with **Actions > Deploy > Run workflow**.

Pipelines and jobs keep their existing run-as identity. The service principal only deploys definitions. A further hardening step is to set `run_as` on the prod target to the service principal, which then needs the same data access as the pipelines.

## Paid trial (Phase 7 only)
A 14-day trial on AWS, Azure or GCP unlocks the account console, multiple workspaces, workspace-catalog bindings, SCIM, service principals at account level and clean rooms. Start it only when Phases 0–6 are done, so the trial clock is spent on the enterprise features.

## Phases 3 to 5 (all from the Web Terminal, repo root)
```bash
# ABAC: first create the governed tag `phi` (Catalog > Governed tags) with values
# direct_identifier, quasi_identifier, clinical. Then:
python scripts/run_sql.py -f governance/abac/policies.sql --env dev
python scripts/run_sql.py -f governance/abac/demo.sql --env dev     # new table, masked automatically

python scripts/run_sql.py -f governance/sql/20_sharing.sql --env dev # share (recipient needs external sharing)

bash lakebase/setup.sh dev                                           # Lakebase project + synced tables
databricks bundle deploy -t dev && databricks bundle run access_ops -t dev   # app + dashboard
# then the grants in lakebase/README.md

python genie/create_space.py --env dev                               # Genie space
```
After `git push`, update the Git folder with `databricks repos update <git-folder-id> --branch main` (or click **Pull**).
The Web Terminal disconnects after a while; reopen it from the Git folder dialog.

Live objects from the first run: dashboard **NYC Care Access (dev)**, Genie space **NYC Care Access (dev)**, app **access-ops-dev**.

## Promote to prod (same workspace, `*_prod` catalogs)
ADR-0005: environments are catalog suffixes on one workspace. The first prod rollout is the same two-step bootstrap as dev:
```bash
python scripts/run_sql.py -f governance/sql/01_catalogs.sql --env prod   # catalogs must exist before pipelines deploy
databricks bundle deploy -t prod                                          # files copied to /Workspace/Shared/.bundle/...
databricks bundle run apply_governance -t prod                            # tags, masks, row filter, grants
python scripts/run_sql.py -f governance/abac/policies.sql --env prod      # ABAC
databricks bundle run daily_refresh -t prod                               # ~5 minutes end to end
```
First prod run: 9,444,752 trips, 31,737 NEMT rides, 102 published k-anonymous cells, identical to dev.
The Lakebase app and Genie space stay dev-only (Free Edition allows one Lakebase project); the dashboard is deployed per target (`dataset_catalog: exchange_<env>`).

From then on prod is deployed by CI (`deploy.yml`, manual `workflow_dispatch` with target `prod`, gated by a GitHub `prod` environment) once `DATABRICKS_HOST` and a token are stored as GitHub secrets.

## Rebuild the health domain and retrain
```bash
databricks bundle run regenerate_health -t dev   # new synthetic batch, full refresh of health + exchange, retrain model
```

First run after adding vendor and rush-hour delay drivers (dev, model version 3): 32,296 rides, late rate 34.6%, test ROC AUC 0.66, average precision 0.49. The run needs the pipeline's run-as identity in `health_engineers`, or the ABAC mask breaks the SSN expectation on bronze.
