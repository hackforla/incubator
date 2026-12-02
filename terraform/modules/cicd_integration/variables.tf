variable "project_name" {
  type        = string
  description = "HfLA project name (vrms, home-unite-us, etc)"
}

variable "repository_name" {
  type        = string
  description = "GitHub repository name, without any organizations or prefix - for example, `HomeUniteUs`"
}

variable "aws_enabled" {
  type        = bool
  default     = true
  description = "Create the AWS IAM role for GitHub Actions. Turning it off destroys the role."
}

variable "azure_enabled" {
  type        = bool
  default     = false
  description = "Create the Azure CI identity. Needs `repository_id`, `azure_resource_group_name` and `azure_location`."

  validation {
    condition     = !var.azure_enabled || (var.repository_id != null && var.azure_resource_group_name != null && var.azure_location != null)
    error_message = "azure_enabled needs repository_id, azure_resource_group_name and azure_location."
  }
}

variable "repository_id" {
  type        = string
  default     = null
  description = "GitHub's numeric ID for the repository, checked by the Azure federated credential. Get it with `gh api repos/hackforla/<repo> --jq .id`. Only used with `azure_enabled`."

  validation {
    condition     = var.repository_id == null || can(regex("^[0-9]+$", var.repository_id))
    error_message = "repository_id must be GitHub's numeric repository ID."
  }
}

variable "azure_resource_group_name" {
  type        = string
  default     = null
  description = "The project's Azure resource group, the `resource_group_name` output of the `azure-project` module. Only used with `azure_enabled`."
}

variable "azure_location" {
  type        = string
  default     = null
  description = "The project's Azure region, the `location` output of the `azure-project` module. Only used with `azure_enabled`."
}

output "role_name" {
  value       = one(aws_iam_role.builder[*].name)
  description = "IAM role name that will be assumed by GitHub actions when running. Null when `aws_enabled` is false."
}

output "role_arn" {
  value       = one(aws_iam_role.builder[*].arn)
  description = "IAM role ARN, for the `role-to-assume` input of `aws-actions/configure-aws-credentials`. Null when `aws_enabled` is false."
}

output "azure_client_id" {
  value       = one(azurerm_user_assigned_identity.ci[*].client_id)
  description = "Client ID of the Azure CI identity, for the `client-id` input of `azure/login`. Null when `azure_enabled` is false."
}

output "azure_principal_id" {
  value       = one(azurerm_user_assigned_identity.ci[*].principal_id)
  description = "Principal ID of the Azure CI identity, for granting it rights on the project's Web Apps. Null when `azure_enabled` is false."
}
