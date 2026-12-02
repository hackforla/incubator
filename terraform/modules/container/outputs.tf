output "task_role_arn" {
  description = "ARN of the task role that this container uses. This is the role application code runs as, and the place project-specific AWS permissions go. See [Container Permissions](https://github.com/hackforla/incubator/wiki/Container-Permissions) on the incubator wiki for what it already grants and how to add to it."
  value = one(aws_iam_role.instance[*].arn)
}

output "task_role_name" {
  description = "IAM role name of the task role that this container uses."
  value = one(aws_iam_role.instance[*].name)
}

output "execution_role_arn" {
  description = "ARN of the execution role generated for this container. It pulls the image, writes logs and reads secrets, scoped to this container's project."
  value = one(aws_iam_role.execution[*].arn)
}

output "execution_role_name" {
  description = "IAM role name of the execution role generated for this container."
  value = one(aws_iam_role.execution[*].name)
}

output "azure_web_app_id" {
  description = "Resource ID of the Azure Web App. Null when `azure_enabled` is false."
  value       = try(local.azure_web_app.id, null)
}

output "azure_web_app_name" {
  description = "Name of the Azure Web App. Null when `azure_enabled` is false."
  value       = try(local.azure_web_app.name, null)
}

output "azure_default_hostname" {
  description = "The Web App's `<name>.azurewebsites.net` hostname, which works before any custom hostname is bound. Null when `azure_enabled` is false."
  value       = try(local.azure_web_app.output.properties.defaultHostName, null)
}

# Everything the dns-entry module needs to bind a hostname to the app. try() because
# Terraform evaluates outputs for AWS-only callers too.
output "azure_web_app" {
  description = "The Web App, for the `dns-entry` module's `azure_web_app` input. Null when `azure_enabled` is false."
  value = var.azure_enabled ? {
    id                            = try(local.azure_web_app.id, null)
    name                          = try(local.azure_web_app.name, null)
    resource_group_name           = local.azure_project.resource_group_name
    default_hostname              = try(local.azure_web_app.output.properties.defaultHostName, null)
    custom_domain_verification_id = try(local.azure_web_app.output.properties.customDomainVerificationId, null)
    inbound_ip_address            = try(local.azure_web_app.output.properties.inboundIpAddress, null)
  } : null
}
