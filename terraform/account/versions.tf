terraform {
  required_version = ">= 1.6"
  required_providers {
    databricks = {
      source  = "databricks/databricks"
      version = "~> 1.60"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
  # Remote state with locking in real use, e.g. S3 + DynamoDB in the platform account.
}

# Account-level provider (accounts console). Needs a paid account: Free Edition has none.
# Auth: DATABRICKS_CLIENT_ID / DATABRICKS_CLIENT_SECRET of an account-admin service principal.
provider "databricks" {
  alias      = "mws"
  host       = "https://accounts.cloud.databricks.com"
  account_id = var.databricks_account_id
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      project     = "nyc-mobility-health"
      managed_by  = "terraform/account"
      data_domain = "platform"
    }
  }
}
