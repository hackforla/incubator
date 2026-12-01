output "azure_resource_group_name" {
  description = "Resource group holding the shared Azure platform."
  value       = azurerm_resource_group.platform.name
}

output "azure_service_plan_id" {
  description = "ID of the shared App Service plan every project's Web Apps run on."
  value       = azurerm_service_plan.platform.id
}

output "azure_container_registry_name" {
  description = "Name of the shared container registry."
  value       = azurerm_container_registry.platform.name
}

output "azure_container_registry_id" {
  description = "ID of the shared container registry, the scope for repository-conditioned role assignments."
  value       = azurerm_container_registry.platform.id
}

output "azure_container_registry_login_server" {
  description = "Login server of the shared container registry, e.g. for image references."
  value       = azurerm_container_registry.platform.login_server
}

output "azure_aws_credential_audience_client_id" {
  description = "Client ID of the Entra app registration Azure apps request as the audience when exchanging their identity for AWS credentials."
  value       = azuread_application.aws_credential_audience.client_id
}

output "azure_postgres_fqdn" {
  description = "Host name of the shared Azure PostgreSQL server."
  value       = azurerm_postgresql_flexible_server.platform.fqdn
}

output "azure_postgres_admin_login" {
  description = "Admin login of the shared Azure PostgreSQL server."
  value       = azurerm_postgresql_flexible_server.platform.administrator_login
}

# Only for the root postgresql.azure provider. Not re-exported at the root: the password
# is read from the Key Vault, or from state by Terraform itself.
output "azure_postgres_admin_password" {
  description = "Admin password of the shared Azure PostgreSQL server, for the root postgresql.azure provider."
  value       = random_password.postgres_admin.result
  sensitive   = true
}

output "azure_key_vault_id" {
  description = "ID of the platform Key Vault, which holds the Postgres admin password."
  value       = azurerm_key_vault.platform.id
}
