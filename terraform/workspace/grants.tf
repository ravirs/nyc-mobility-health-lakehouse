# Catalog-level grants for producers, and narrow grants for consumers.
# databricks_grants is authoritative: it removes any grant on the object not listed here.

resource "databricks_grants" "mobility" {
  count   = var.manage_grants ? 1 : 0
  catalog = databricks_catalog.domain["mobility"].name
  grant {
    principal  = "mobility_engineers"
    privileges = ["USE_CATALOG", "USE_SCHEMA", "SELECT", "MODIFY", "CREATE_TABLE", "CREATE_MATERIALIZED_VIEW", "CREATE_FUNCTION", "READ_VOLUME", "WRITE_VOLUME"]
  }
  grant {
    principal  = "analysts"
    privileges = ["USE_CATALOG"]
  }
}

resource "databricks_grants" "mobility_gold" {
  count  = var.manage_grants ? 1 : 0
  schema = databricks_schema.layer["mobility.gold"].id
  grant {
    principal  = "analysts"
    privileges = ["USE_SCHEMA", "SELECT"]
  }
}

resource "databricks_grants" "health" {
  count   = var.manage_grants ? 1 : 0
  catalog = databricks_catalog.domain["health"].name
  grant {
    principal  = "health_engineers"
    privileges = ["USE_CATALOG", "USE_SCHEMA", "SELECT", "MODIFY", "CREATE_TABLE", "CREATE_MATERIALIZED_VIEW", "CREATE_FUNCTION", "READ_VOLUME", "WRITE_VOLUME"]
  }
  grant {
    principal  = "care_coordinators"
    privileges = ["USE_CATALOG"]
  }
}

resource "databricks_grants" "exchange" {
  count   = var.manage_grants ? 1 : 0
  catalog = databricks_catalog.domain["exchange"].name
  grant {
    principal  = "health_engineers"
    privileges = ["USE_CATALOG", "USE_SCHEMA", "SELECT", "MODIFY", "CREATE_TABLE", "CREATE_MATERIALIZED_VIEW"]
  }
  grant {
    principal  = "analysts"
    privileges = ["USE_CATALOG", "USE_SCHEMA", "SELECT"]
  }
}

resource "databricks_grants" "ops" {
  count   = var.manage_grants ? 1 : 0
  catalog = databricks_catalog.domain["ops"].name
  grant {
    principal  = "auditors"
    privileges = ["USE_CATALOG", "USE_SCHEMA", "SELECT"]
  }
}
