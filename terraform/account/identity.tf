# Unity Catalog metastore (one per region) and account-level identities.

resource "databricks_metastore" "this" {
  provider      = databricks.mws
  name          = "${var.prefix}-${var.region}"
  region        = var.region
  owner         = databricks_group.this["platform_admins"].display_name
  force_destroy = false
}

resource "databricks_metastore_assignment" "this" {
  for_each     = databricks_mws_workspaces.this
  provider     = databricks.mws
  metastore_id = databricks_metastore.this.id
  workspace_id = each.value.workspace_id
}

# Groups. In production these come from the IdP through SCIM provisioning; Terraform
# owns only their workspace assignments. Declared here so the model is complete.
resource "databricks_group" "this" {
  for_each     = var.account_groups
  provider     = databricks.mws
  display_name = each.key
}

locals {
  group_assignments = merge([
    for g, cfg in var.account_groups : {
      for ws in cfg.workspaces : "${g}:${ws}" => { group = g, env = ws, admin = cfg.admin }
    }
  ]...)
}

resource "databricks_mws_permission_assignment" "groups" {
  for_each     = local.group_assignments
  provider     = databricks.mws
  workspace_id = databricks_mws_workspaces.this[each.value.env].workspace_id
  principal_id = databricks_group.this[each.value.group].id
  permissions  = each.value.admin ? ["ADMIN"] : ["USER"]
}

# One deploy identity per environment: CI for prod can never touch dev and vice versa.
resource "databricks_service_principal" "deploy" {
  for_each     = var.environments
  provider     = databricks.mws
  display_name = "github-deploy-${each.key}"
}

resource "databricks_mws_permission_assignment" "deploy" {
  for_each     = var.environments
  provider     = databricks.mws
  workspace_id = databricks_mws_workspaces.this[each.key].workspace_id
  principal_id = databricks_service_principal.deploy[each.key].id
  permissions  = ["ADMIN"]
}

# The prod deploy SP is the run-as identity of prod pipelines, so it must be exempt
# from the ABAC masks on raw PHI (see docs/design/governance.md, "Lesson learned").
resource "databricks_group_member" "deploy_health_engineers" {
  provider  = databricks.mws
  group_id  = databricks_group.this["health_engineers"].id
  member_id = databricks_service_principal.deploy["prod"].id
}
