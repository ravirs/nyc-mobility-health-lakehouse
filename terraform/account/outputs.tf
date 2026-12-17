output "workspace_urls" {
  description = "Workspace URL per environment."
  value       = { for k, ws in databricks_mws_workspaces.this : k => ws.workspace_url }
}

output "workspace_ids" {
  description = "Feed into terraform/workspace (bind_to_workspace_id) to isolate *_prod catalogs."
  value       = { for k, ws in databricks_mws_workspaces.this : k => ws.workspace_id }
}

output "metastore_id" {
  value = databricks_metastore.this.id
}

output "deploy_service_principals" {
  description = "Application IDs to store as DATABRICKS_CLIENT_ID in each GitHub environment."
  value       = { for k, sp in databricks_service_principal.deploy : k => sp.application_id }
}
