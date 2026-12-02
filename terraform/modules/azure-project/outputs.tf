output "resource_group_name" {
  description = "Name of the project's resource group. Pass it to `cicd_integration` as `azure_resource_group_name`."
  value       = azurerm_resource_group.this.name
}

output "resource_group_id" {
  description = "ID of the project's resource group."
  value       = azurerm_resource_group.this.id
}

output "location" {
  description = "Azure region of the project's resources, the same as the shared platform's. Pass it to `cicd_integration` as `azure_location`."
  value       = azurerm_resource_group.this.location
}

output "identity_id" {
  description = "Resource ID of the identity the project's Web Apps run as."
  value       = azurerm_user_assigned_identity.app.id
}

output "identity_client_id" {
  description = "Client ID of the identity the project's Web Apps run as."
  value       = azurerm_user_assigned_identity.app.client_id
}

output "identity_principal_id" {
  description = "Principal ID of the identity the project's Web Apps run as. AWS roles for the credential sidecar check it as the token's `sub`."
  value       = azurerm_user_assigned_identity.app.principal_id
}

# Depends on the wait for incubator-tf-apply's write role, so a secret module given this
# ID never writes before it can.
output "key_vault_id" {
  description = "ID of the project's Key Vault. Pass it to the `secret` module as `key_vault_id`."
  value       = azurerm_key_vault.this.id
  depends_on  = [time_sleep.vault_apply_write]
}

output "key_vault_name" {
  description = "Name of the project's Key Vault."
  value       = azurerm_key_vault.this.name
}

output "key_vault_uri" {
  description = "URI of the project's Key Vault."
  value       = azurerm_key_vault.this.vault_uri
}
