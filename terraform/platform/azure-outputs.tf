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
