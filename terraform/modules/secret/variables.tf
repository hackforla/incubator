variable "project_name" {
  type = string
  description = "HfLA project name (vrms, home-unite-us, etc)"
}

variable "application_type" {
  type = string
  description = "frontend, backend, or fullstack"
}

variable "environment" {
  type = string
  default = ""
  description = "what environment this is for - staging, production, etc"
}

variable "name" {
  type = string
  description = "secret name"
}

variable "length" {
  type    = number
  default = 48
  description = "if letting the module set the secret value, the length of the generated random secret"
}

variable "value" {
  type = string
  default = null
  description = "when set, the secret value, otherwise generated at random"
}

variable "aws_enabled" {
  type        = bool
  default     = true
  description = "Store the secret as an SSM parameter. Turning it off destroys the parameter and its value."
}

variable "azure_enabled" {
  type        = bool
  default     = false
  description = "Store the secret in the project's Key Vault. Needs `key_vault_id`."

  validation {
    condition     = !var.azure_enabled || var.key_vault_id != null
    error_message = "azure_enabled needs key_vault_id."
  }
}

variable "key_vault_id" {
  type        = string
  default     = null
  description = "ID of the project's Key Vault, the `key_vault_id` output of the `azure-project` module. Only used with `azure_enabled`."
}
