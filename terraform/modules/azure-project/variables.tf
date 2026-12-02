variable "project_name" {
  type        = string
  description = "HfLA project name from the tag standard (vrms, home-unite-us, civic-tech-index, etc). It names the resource group, the identity, the Key Vault and the registry repository prefix."

  validation {
    # Key Vault names are at most 24 characters, and the vault is hfla-<project>.
    condition     = can(regex("^[a-z][a-z0-9-]{1,17}[a-z0-9]$", var.project_name))
    error_message = "project_name must be 3 to 19 characters of lowercase letters, digits and hyphens, starting with a letter and not ending with a hyphen."
  }
}

variable "role_assignments" {
  type = map(object({
    principal_id         = string
    role_definition_name = string
    principal_type       = optional(string)
  }))
  default     = {}
  description = "Extra role assignments at the project's resource group scope, for people or groups, keyed by any stable name. For example `{ leads = { principal_id = \"...\", role_definition_name = \"Reader\", principal_type = \"Group\" } }`."
}
