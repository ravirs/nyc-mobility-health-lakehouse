output "catalogs" {
  value = { for k, c in databricks_catalog.domain : k => c.name }
}

output "landing_volumes" {
  value = { for k, v in databricks_volume.landing : k => "/Volumes/${v.catalog_name}/${v.schema_name}/${v.name}" }
}
