variable "databricks_host" {
  type        = string
  description = "Workspace URL, e.g. https://dbc-xxxx.cloud.databricks.com"
}

variable "env" {
  type        = string
  default     = "dev"
  description = "Environment suffix for catalog names"
  validation {
    condition     = contains(["dev", "prod"], var.env)
    error_message = "env must be dev or prod"
  }
}

variable "manage_grants" {
  type        = bool
  default     = true
  description = "Set false until the groups exist in the workspace."
}

variable "bind_to_workspace_id" {
  type        = number
  default     = null
  description = "Workspace ID to bind this environment's catalogs to (ISOLATED mode). Leave null on Free Edition (one workspace)."
}
