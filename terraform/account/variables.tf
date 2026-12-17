variable "databricks_account_id" {
  type        = string
  description = "Databricks account ID (accounts console, top-right menu)."
}

variable "region" {
  type        = string
  default     = "us-east-2"
  description = "AWS region for the workspaces and the metastore."
}

variable "prefix" {
  type        = string
  default     = "nyc-access"
  description = "Name prefix for every cloud and Databricks object."
}

variable "environments" {
  type        = set(string)
  default     = ["dev", "prod"]
  description = "One workspace per environment (replaces the single Free Edition workspace, see ADR-0005)."
}

variable "vpc_cidr" {
  type        = string
  default     = "10.20.0.0/16"
  description = "CIDR for the customer-managed VPC shared by the workspaces' compute plane."
}

variable "private_subnet_cidrs" {
  type        = list(string)
  default     = ["10.20.0.0/19", "10.20.32.0/19"]
  description = "Two private subnets in different AZs (Databricks requirement)."
}

variable "privatelink_subnet_cidrs" {
  type        = list(string)
  default     = ["10.20.250.0/26", "10.20.250.64/26"]
  description = "Small subnets that hold the PrivateLink interface endpoints."
}

variable "workspace_vpce_service" {
  type        = string
  description = "Regional PrivateLink service name for the workspace (REST API / front end). See the Databricks PrivateLink docs for your region."
}

variable "relay_vpce_service" {
  type        = string
  description = "Regional PrivateLink service name for the secure cluster connectivity relay."
}

variable "public_access_enabled" {
  type        = bool
  default     = false
  description = "false = the workspace UI and API are reachable only over PrivateLink (front-end private link)."
}

variable "account_groups" {
  type = map(object({
    workspaces = set(string)
    admin      = optional(bool, false)
  }))
  description = "Account-level groups (normally synced from the IdP by SCIM) and the workspaces they are assigned to."
  default = {
    platform_admins       = { workspaces = ["dev", "prod"], admin = true }
    mobility_engineers    = { workspaces = ["dev", "prod"] }
    health_engineers      = { workspaces = ["dev", "prod"] }
    phi_readers           = { workspaces = ["prod"] }
    care_region_bronx     = { workspaces = ["prod"] }
    care_region_brooklyn  = { workspaces = ["prod"] }
    care_region_manhattan = { workspaces = ["prod"] }
    care_region_queens    = { workspaces = ["prod"] }
    analysts              = { workspaces = ["dev", "prod"] }
  }
}
