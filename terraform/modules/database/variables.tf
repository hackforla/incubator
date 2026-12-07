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
  description = "what environment this is for - staging, production, etc"
}

variable "extensions" {
  type        = set(string)
  default     = []
  description = "PostgreSQL extensions to create in the database, for example `[\"postgis\"]`. Extensions they depend on are installed with them by CASCADE, so list only the ones the application uses."
}

variable "azure_enabled" {
  type        = bool
  default     = false
  description = "Create the database and roles on the shared Azure server, and store the credentials in the project's Key Vault. Needs `key_vault_id`, and the `postgresql.azure` provider passed in (see above)."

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

variable "search_path" {
  type        = list(string)
  default     = null
  description = "Schemas set as the `search_path` of all three roles, for an application whose tables are not in `public`, for example `[\"cti_stage\"]`. Left unset, the roles keep PostgreSQL's default."
}




output "azure_host" {
  value       = one(data.azurerm_postgresql_flexible_server.shared[*].fqdn)
  description = "Hostname of the shared Azure PostgreSQL server. Null when `azure_enabled` is false."
}

output "port" {
  value = 5432
  description = "running port of the postgresql database"
}

output "database" {
  value = one(postgresql_database.azure_db[*].name)
  description = "name of created postgresql database"
}

output "owner_username" {
  value = one(postgresql_role.azure_db_owner[*].name)
  description = "login username of 'owner' user"
}

output "user_username" {
  value = one(postgresql_role.azure_db_user[*].name)
  description = "login username of 'user' user"
}

output "viewer_username" {
  value = one(postgresql_role.azure_db_viewer[*].name)
  description = "login username of 'viewer' user"
}

output "owner_username_key_vault_secret_id" {
  value       = module.db_owner_username.key_vault_secret_id
  description = "Versionless Key Vault secret ID of the username of 'owner' user, for the `container` module's `keyVaultSecretId`. Null when `azure_enabled` is false."
}

output "user_username_key_vault_secret_id" {
  value       = module.db_user_username.key_vault_secret_id
  description = "Versionless Key Vault secret ID of the username of 'user' user, for the `container` module's `keyVaultSecretId`. Null when `azure_enabled` is false."
}

output "viewer_username_key_vault_secret_id" {
  value       = module.db_viewer_username.key_vault_secret_id
  description = "Versionless Key Vault secret ID of the username of 'viewer' user, for the `container` module's `keyVaultSecretId`. Null when `azure_enabled` is false."
}

output "owner_password_key_vault_secret_id" {
  value       = module.db_owner_password.key_vault_secret_id
  description = "Versionless Key Vault secret ID of the password for 'owner' user, for the `container` module's `keyVaultSecretId`. Null when `azure_enabled` is false."
}

output "user_password_key_vault_secret_id" {
  value       = module.db_user_password.key_vault_secret_id
  description = "Versionless Key Vault secret ID of the password for 'user' user, for the `container` module's `keyVaultSecretId`. Null when `azure_enabled` is false."
}

output "viewer_password_key_vault_secret_id" {
  value       = module.db_viewer_password.key_vault_secret_id
  description = "Versionless Key Vault secret ID of the password for 'viewer' user, for the `container` module's `keyVaultSecretId`. Null when `azure_enabled` is false."
}

output "owner_password" {
  value = module.db_owner_password.value
  sensitive = true
  description = "'owner' user password credential"
}

output "user_password" {
  value = module.db_user_password.value
  sensitive = true
  description = "'user' user password credential"
}

output "viewer_password" {
  value = module.db_viewer_password.value
  sensitive = true
  description = "'viewer' user password credential"
}
