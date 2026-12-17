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
