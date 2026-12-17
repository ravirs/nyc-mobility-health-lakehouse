terraform {
  required_version = ">= 1.6"
  required_providers {
    databricks = {
      source  = "databricks/databricks"
      version = "~> 1.60"
    }
  }
  # For a team setup, use a remote backend (S3/ADLS/GCS or Terraform Cloud) with state locking.
}

# Workspace-level provider. Free Edition has no account console, so account-level resources
# (metastore, account groups, service principals) are out of scope here; see ADR-0005.
provider "databricks" {
  host = var.databricks_host
  # Auth comes from DATABRICKS_TOKEN or DATABRICKS_CLIENT_ID/SECRET in the environment.
}
