locals {
  domains = {
    mobility = {
      comment     = "Mobility domain: NYC TLC trips, zones, weather."
      owner_group = "mobility_engineers"
      sensitivity = "public"
      schemas     = ["landing", "bronze", "silver", "gold"]
    }
    health = {
      comment     = "Health domain: synthetic patients, encounters, NEMT rides. RESTRICTED."
      owner_group = "health_engineers"
      sensitivity = "restricted"
      schemas     = ["landing", "bronze", "silver", "gold", "governance", "ml"]
    }
    exchange = {
      comment     = "Cross-domain data products. Privacy-safe aggregates only."
      owner_group = "health_engineers"
      sensitivity = "internal"
      schemas     = ["products"]
    }
    ops = {
      comment     = "Platform operations: audit, lineage and cost views."
      owner_group = "platform_admins"
      sensitivity = "confidential"
      schemas     = ["audit", "cost"]
    }
  }

  schemas = merge([
    for d, cfg in local.domains : {
      for s in cfg.schemas : "${d}.${s}" => { domain = d, schema = s }
    }
  ]...)

  landing_domains = ["mobility", "health"]
}

resource "databricks_catalog" "domain" {
  for_each = local.domains
  name     = "${each.key}_${var.env}"
  comment  = each.value.comment
  properties = {
    data_domain = each.key
    data_owner  = each.value.owner_group
    sensitivity = each.value.sensitivity
  }
  force_destroy = var.env == "dev"
  # Multi-workspace setup: a catalog bound to one workspace is invisible from the others.
  isolation_mode = var.bind_to_workspace_id == null ? "OPEN" : "ISOLATED"
}

resource "databricks_schema" "layer" {
  for_each     = local.schemas
  catalog_name = databricks_catalog.domain[each.value.domain].name
  name         = each.value.schema
}

resource "databricks_volume" "landing" {
  for_each     = toset(local.landing_domains)
  catalog_name = databricks_catalog.domain[each.key].name
  schema_name  = databricks_schema.layer["${each.key}.landing"].name
  name         = "raw"
  volume_type  = "MANAGED"
  comment      = "Immutable raw files for the ${each.key} domain."
}

# Workspace-catalog binding (paid tier, terraform/account creates the workspaces).
# Example: *_prod catalogs bound only to the prod workspace, so dev users and dev jobs
# cannot read production data even with a grant.
resource "databricks_workspace_binding" "domain" {
  for_each       = var.bind_to_workspace_id == null ? {} : databricks_catalog.domain
  securable_name = each.value.name
  securable_type = "catalog"
  workspace_id   = var.bind_to_workspace_id
  binding_type   = "BINDING_TYPE_READ_WRITE"
}
