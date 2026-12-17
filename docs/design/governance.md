# Governance model

This page describes how Unity Catalog enforces *who can see what* across the mobility, health and exchange domains. All SQL lives in [`governance/`](https://github.com/ravirs/nyc-mobility-health-lakehouse/tree/main/governance).

## Principles

1. **Least privilege by default.** Consumers get `SELECT` on gold and exchange only. No one but the domain team can see bronze or silver.
2. **Classify once, enforce everywhere.** Sensitivity is a *tag* on a column. Policies key off tags, so a new PHI column is protected the moment it is tagged, not when someone remembers to add a mask.
3. **PHI never leaves its domain.** Cross-domain use happens through k-anonymous aggregates in `exchange`.
4. **Everything as code.** Grants, tags, masks and policies are SQL files applied by CI, never clicked in the UI.
5. **Prove it.** Audit and lineage views show every PHI read and where every exchange product came from.

## Classification taxonomy

| Tag key | Values | Applied to |
|---|---|---|
| `data_domain` | `mobility`, `health`, `exchange`, `ops` | Catalogs |
| `data_owner` | group name | Catalogs and schemas |
| `sensitivity` | `public`, `internal`, `confidential`, `restricted` | Tables |
| `phi` | `direct_identifier`, `quasi_identifier`, `clinical` | Columns |
| `pii` | `true` | Columns |
| `retention_days` | integer | Tables |
| `quality_tier` | `bronze`, `silver`, `gold`, `certified` | Tables |

Direct identifiers (HIPAA Safe Harbor style): name, SSN, address, phone, exact birthdate, medical record number.
Quasi-identifiers: ZIP, birth year, gender, race. These are allowed in aggregates only.

## Access matrix

| | landing | bronze | silver | gold | exchange | ops |
|---|---|---|---|---|---|---|
| `platform_admins` | owner | owner | owner | owner | owner | owner |
| `mobility_engineers` | RW (mobility) | RW (mobility) | RW (mobility) | RW (mobility) | read | - |
| `health_engineers` | RW (health) | RW (health) | RW (health) | RW (health) | read | - |
| `analysts` | - | - | - | read (mobility only) | read | - |
| `care_coordinators` + `care_region_*` | - | - | read (health, masked, row-filtered) | read (health, row-filtered) | read | - |
| `auditors` | - | - | - | - | - | read |

## Enforcement layers

### 1. Grants (`governance/sql/02_grants.sql`)
Standard UC privileges: `USE CATALOG`, `USE SCHEMA`, `SELECT`, `MODIFY`, `READ VOLUME`, granted to groups only, never to individual users.

### 2. Column masks (`governance/sql/04_masks.sql`)
SQL UDFs in a dedicated `governance` schema:

```sql
CREATE OR REPLACE FUNCTION health_dev.governance.mask_direct_identifier(v STRING)
RETURN CASE WHEN is_account_group_member('phi_readers') THEN v ELSE '***REDACTED***' END;
```

Dates of birth are generalized to the year instead of fully redacted, so analysts keep useful signal.

### 3. Row filters (`governance/sql/05_row_filters.sql`)
Care coordinators see patients in their borough only:

```sql
CREATE OR REPLACE FUNCTION health_dev.governance.borough_filter(borough STRING)
RETURN is_account_group_member('phi_readers')
    OR is_account_group_member(concat('care_region_', lower(replace(borough, ' ', '_'))));
```

### 4. ABAC policies (`governance/abac/policies.sql`)
Tag-driven policies at catalog scope. One policy replaces dozens of per-column `ALTER TABLE ... SET MASK` statements, and it covers tables that do not exist yet. This is the *scalable* answer to "how do you govern 10,000 tables?".

Verified on Free Edition: a **governed tag** `phi` (allowed values `direct_identifier`, `quasi_identifier`, `clinical`) plus two catalog-level policies. `governance/abac/demo.sql` creates a brand-new table, tags two columns, and they come back `***REDACTED***` with no per-table mask. ABAC coexists with the inline masks and row filter on `silver.patients`.

**Lesson learned (good interview story):** a catalog-wide mask also applies to the *pipeline's own* read of `bronze.patients_raw`. After ABAC went live, the health pipeline saw `***REDACTED***` SSNs and its `synthetic_ssn` fail-mode expectation stopped the update. Fix: the policies exempt `health_engineers`, and the pipeline's run-as identity belongs to that group (a service principal in production). Expectations caught a governance change before bad data was published.

### 4b. Delta Sharing (`governance/sql/20_sharing.sql`)
Share `nyc_care_access_<env>` contains only the two exchange materialized views (`ALTER SHARE ... ADD MATERIALIZED VIEW`). Creating a recipient needs **external Delta Sharing** enabled on the metastore. It is off by default on Free Edition and we left it off on purpose: no data leaves the workspace in the demo. The recipient statements are in the file, commented, ready for a paid workspace.

### 4c. Lakebase: governance does not travel
UC masks and row filters stop at the synced-table boundary. The Access Ops app therefore gets its own Postgres role (the app service principal), least-privilege grants (`lakebase/grant_app.sql`: SELECT on synced tables, INSERT on notes only) and enforces borough scope itself from `care_region_*` group membership.

### 5. Data product guardrails
Each exchange product has a YAML contract (`contracts/`) and a pipeline expectation `EXPECT (patient_count >= 11) ON VIOLATION FAIL UPDATE`. A small cell can never be published.

### 6. Audit and lineage (`ops/sql/`)
- `ops_<env>.audit.phi_access_log`: reads of tables tagged `sensitivity=restricted`, from `system.access.audit`.
- `ops_<env>.audit.exchange_lineage`: upstream tables of every exchange product, from `system.access.table_lineage`.
- `ops_<env>.cost.usage_by_domain`: DBU usage by `data_domain` tag, from `system.billing.usage`.

## Interview talking points

- *Why tags and ABAC instead of only masks?* Masks scale linearly with tables, while policies scale with the number of rules.
- *Why not just a view with the PHI columns removed?* Views drift, can be bypassed by anyone with table access, and do not travel with the data. Masks and filters are enforced on the table itself, on every engine.
- *How do you prove compliance?* Show the audit view, the lineage graph of an exchange product, and the CI log that applied the policies.
