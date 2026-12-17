# One workspace per environment, all on the same VPC, CMK and regional metastore.

# Cross-account role Databricks assumes to launch compute in this AWS account.
data "databricks_aws_assume_role_policy" "this" {
  provider    = databricks.mws
  external_id = var.databricks_account_id
}

data "databricks_aws_crossaccount_policy" "this" {
  provider    = databricks.mws
  policy_type = "customer"
}

resource "aws_iam_role" "cross_account" {
  name               = "${var.prefix}-crossaccount"
  assume_role_policy = data.databricks_aws_assume_role_policy.this.json
}

resource "aws_iam_role_policy" "cross_account" {
  name   = "${var.prefix}-crossaccount"
  role   = aws_iam_role.cross_account.id
  policy = data.databricks_aws_crossaccount_policy.this.json
}

resource "databricks_mws_credentials" "this" {
  provider         = databricks.mws
  credentials_name = "${var.prefix}-creds"
  role_arn         = aws_iam_role.cross_account.arn
}

# Root (DBFS) bucket per workspace. Domain data lives in UC managed storage, not here.
resource "aws_s3_bucket" "root" {
  for_each      = var.environments
  bucket        = "${var.prefix}-${each.key}-root"
  force_destroy = false
}

resource "aws_s3_bucket_public_access_block" "root" {
  for_each                = aws_s3_bucket.root
  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "root" {
  for_each = aws_s3_bucket.root
  bucket   = each.value.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.workspace.arn
    }
  }
}

data "databricks_aws_bucket_policy" "root" {
  for_each = aws_s3_bucket.root
  provider = databricks.mws
  bucket   = each.value.bucket
}

resource "aws_s3_bucket_policy" "root" {
  for_each = aws_s3_bucket.root
  bucket   = each.value.id
  policy   = data.databricks_aws_bucket_policy.root[each.key].json
}

resource "databricks_mws_storage_configurations" "root" {
  for_each                   = aws_s3_bucket.root
  provider                   = databricks.mws
  account_id                 = var.databricks_account_id
  storage_configuration_name = "${var.prefix}-${each.key}-root"
  bucket_name                = each.value.bucket
}

resource "databricks_mws_workspaces" "this" {
  for_each       = var.environments
  provider       = databricks.mws
  account_id     = var.databricks_account_id
  workspace_name = "${var.prefix}-${each.key}"
  aws_region     = var.region
  pricing_tier   = "ENTERPRISE" # compliance security profile, CMK and PrivateLink need Enterprise

  credentials_id                           = databricks_mws_credentials.this.credentials_id
  storage_configuration_id                 = databricks_mws_storage_configurations.root[each.key].storage_configuration_id
  network_id                               = databricks_mws_networks.this.network_id
  private_access_settings_id               = databricks_mws_private_access_settings.this.private_access_settings_id
  managed_services_customer_managed_key_id = databricks_mws_customer_managed_keys.workspace.customer_managed_key_id
  storage_customer_managed_key_id          = databricks_mws_customer_managed_keys.workspace.customer_managed_key_id
}
