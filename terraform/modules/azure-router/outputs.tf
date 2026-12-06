# Everything the dns-entry module needs to bind a hostname to the router, in the same shape as
# the container module's azure_web_app output.
output "azure_web_app" {
  description = "The router's Web App, for the `dns-entry` module's `azure_web_app` input."
  value = {
    id                            = local.web_app.id
    name                          = local.web_app.name
    resource_group_name           = var.azure_project.resource_group_name
    default_hostname              = local.web_app.output.properties.defaultHostName
    custom_domain_verification_id = local.web_app.output.properties.customDomainVerificationId
    inbound_ip_address            = local.web_app.output.properties.inboundIpAddress
  }
}

output "azure_default_hostname" {
  description = "The router's `<name>.azurewebsites.net` hostname, which works before any custom hostname is bound."
  value       = local.web_app.output.properties.defaultHostName
}
