output "task_role_arn" {
  description = "ARN of the task role the credential sidecar assumes: the role application code's AWS calls run as, and the place project-specific AWS permissions go. Null without `azure_sidecar_enabled`. See [Container Permissions](https://github.com/hackforla/incubator/wiki/Container-Permissions) on the incubator wiki for what it already grants and how to add to it."
  value       = one(aws_iam_role.instance[*].arn)
}

output "task_role_name" {
  description = "IAM role name of the task role. Null without `azure_sidecar_enabled`."
  value       = one(aws_iam_role.instance[*].name)
}

output "azure_web_app_id" {
  description = "Resource ID of the Azure Web App."
  value       = local.azure_web_app.id
}

output "azure_web_app_name" {
  description = "Name of the Azure Web App."
  value       = local.azure_web_app.name
}

output "azure_default_hostname" {
  description = "The Web App's `<name>.azurewebsites.net` hostname, which works before any custom hostname is bound."
  value       = local.azure_web_app.output.properties.defaultHostName
}

# Everything the dns-entry module needs to bind a hostname to the app.
output "azure_web_app" {
  description = "The Web App, for the `dns-entry` module's `azure_web_app` input."
  value = {
    id                            = local.azure_web_app.id
    name                          = local.azure_web_app.name
    resource_group_name           = var.azure_project.resource_group_name
    default_hostname              = local.azure_web_app.output.properties.defaultHostName
    custom_domain_verification_id = local.azure_web_app.output.properties.customDomainVerificationId
    inbound_ip_address            = local.azure_web_app.output.properties.inboundIpAddress
  }
}
