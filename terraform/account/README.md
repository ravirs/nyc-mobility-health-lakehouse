# Account-level Terraform (Enterprise target)

The design in [ADR-0007](../../docs/adr/0007-enterprise-network-and-keys.md), as code. It is **validated in CI but not applied**, because Free Edition has no account console.

| File | Creates |
|---|---|
| `network.tf` | Customer-managed VPC, private subnets, security groups, S3/STS endpoints, PrivateLink for the REST API and SCC relay, `databricks_mws_networks`, private access settings |
| `cmk.tf` | KMS key with rotation, and its registration for managed services and storage |
| `workspaces.tf` | Cross-account role, root buckets (KMS-encrypted, public access blocked), one workspace per environment |
| `identity.tf` | Regional UC metastore and assignments, account groups with workspace assignments, one deploy SP per environment |

Apply order: `terraform/account` first, then `terraform/workspace` per environment with `bind_to_workspace_id = <prod workspace id>`, so the `*_prod` catalogs are isolated.

```bash
export DATABRICKS_CLIENT_ID=... DATABRICKS_CLIENT_SECRET=...   # account-admin service principal
terraform init && terraform plan -var-file=terraform.tfvars
```
