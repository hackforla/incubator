variable "project_name" {
  type        = string
  description = "HfLA project name (vrms, home-unite-us, etc)"
}

variable "repository_name" {
  type        = string
  description = "GitHub repository name, without any organizations or prefix - for example, `HomeUniteUs`"
}

variable "repository_id" {
  type        = string
  description = "GitHub's numeric ID for the repository, checked by the federated credential. Get it with `gh api repos/hackforla/<repo> --jq .id`."

  validation {
    condition     = can(regex("^[0-9]+$", var.repository_id))
    error_message = "repository_id must be GitHub's numeric repository ID."
  }
}

variable "azure_resource_group_name" {
  type        = string
  description = "The project's Azure resource group, the `resource_group_name` output of the `azure-project` module."
}

variable "azure_location" {
  type        = string
  description = "The project's Azure region, the `location` output of the `azure-project` module."
}

output "azure_client_id" {
  value       = azurerm_user_assigned_identity.ci.client_id
  description = "Client ID of the CI identity, for the `client-id` input of `azure/login`."
}

output "azure_principal_id" {
  value       = azurerm_user_assigned_identity.ci.principal_id
  description = "Principal ID of the CI identity, for granting it rights on the project's Web Apps."
}
