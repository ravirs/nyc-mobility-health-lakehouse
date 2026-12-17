# Customer-managed keys: one KMS key encrypts managed services (notebooks, secrets, queries)
# and workspace storage (root bucket, cluster EBS). Rotating or revoking it is the kill switch.

data "aws_caller_identity" "current" {}

locals {
  # Databricks control-plane AWS account that must be allowed to use the key.
  databricks_control_plane_account = "414351767826"
}

data "aws_iam_policy_document" "cmk" {
  statement {
    sid       = "AccountAdmin"
    actions   = ["kms:*"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }
  statement {
    sid       = "DatabricksUseOfKey"
    actions   = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:DescribeKey"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${local.databricks_control_plane_account}:root"]
    }
  }
  statement {
    sid       = "DatabricksEbsGrants"
    actions   = ["kms:CreateGrant", "kms:DescribeKey"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = [aws_iam_role.cross_account.arn]
    }
    condition {
      test     = "Bool"
      variable = "kms:GrantIsForAWSResource"
      values   = ["true"]
    }
  }
}

resource "aws_kms_key" "workspace" {
  description             = "${var.prefix} Databricks managed services + storage CMK"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.cmk.json
}

resource "aws_kms_alias" "workspace" {
  name          = "alias/${var.prefix}-databricks"
  target_key_id = aws_kms_key.workspace.key_id
}

resource "databricks_mws_customer_managed_keys" "workspace" {
  provider   = databricks.mws
  account_id = var.databricks_account_id
  aws_key_info {
    key_arn   = aws_kms_key.workspace.arn
    key_alias = aws_kms_alias.workspace.name
  }
  use_cases = ["MANAGED_SERVICES", "STORAGE"]
}
