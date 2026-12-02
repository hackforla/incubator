# The Azure half of this module: the container as a Linux Web App on the shared App Service
# plan. See "Azure" in main.tf's header. Built with azapi because azurerm has no sidecar
# ("sitecontainers") support; every app uses sidecar mode, with or without the credential
# sidecar, so there is one way of building an app.

locals {
  # Null-safe: Terraform evaluates every local even when nothing uses it, and azure_project
  # is null for AWS-only callers.
  azure_project = var.azure_project != null ? var.azure_project : {
    resource_group_id     = null
    resource_group_name   = null
    location              = null
    identity_id           = null
    identity_client_id    = null
    identity_principal_id = null
  }

  azure_tags = {
    managed-by = "terraform-incubator"
  }

  azure_registry       = "hflaincubator.azurecr.io"
  azure_web_app_name   = "hfla-${local.envappname}" # globally unique, becomes <name>.azurewebsites.net
  azure_image          = "${local.azure_registry}/${var.project_name}/${var.application_type}:${coalesce(var.azure_image_tag, var.environment)}"
  azure_sidecar_image  = "${local.azure_registry}/utilities/azure-aws-oidc-sidecar:${var.azure_sidecar_image_tag}"
  azure_sidecar_port   = 8001
  azure_sidecar_region = "us-west-2"

  # Lowest precedence first: the sidecar's settings, then the environment, then the
  # Azure-only overrides, then the secrets as Key Vault references.
  azure_app_settings = merge(
    local.azure_sidecar_enabled ? {
      AWS_CONTAINER_CREDENTIALS_FULL_URI = "http://127.0.0.1:${local.azure_sidecar_port}/"
      AWS_REGION                         = local.azure_sidecar_region
      SIDECAR_ROLE_ARN                   = one(aws_iam_role.instance[*].arn)
      SIDECAR_IDENTITY_CLIENT_ID         = local.azure_project.identity_client_id
    } : {},
    { for e in var.container_environment : e.name => e.value },
    { for e in var.azure_container_environment : e.name => e.value },
    { for s in var.container_environment_secrets : s.name => "@Microsoft.KeyVault(SecretUri=${s.keyVaultSecretId})" if s.keyVaultSecretId != null },
  )

  # kind and serverFarmId are written exactly as Azure stores them, or every plan shows
  # them as drift: a sidecar-mode app is "app,linux", and Azure returns "serverfarms" where
  # azurerm's lookup says "serverFarms". try() because Terraform evaluates locals for
  # AWS-only callers too, where there is no plan to look up.
  azure_web_app_body = {
    kind = "app,linux"
    properties = {
      serverFarmId              = try(replace(one(data.azurerm_service_plan.platform[*].id), "Microsoft.Web/serverFarms", "Microsoft.Web/serverfarms"), null)
      httpsOnly                 = true
      keyVaultReferenceIdentity = local.azure_project.identity_id
      siteConfig = {
        linuxFxVersion             = "SITECONTAINERS"
        alwaysOn                   = true
        http20Enabled              = true
        minTlsVersion              = "1.2"
        ftpsState                  = "Disabled"
        healthCheckPath            = var.health_check_path
        acrUseManagedIdentityCreds = true
        acrUserManagedIdentityID   = local.azure_project.identity_client_id
        appSettings                = [for k, v in local.azure_app_settings : { name = k, value = v }]
      }
    }
  }

  azure_web_app_exports = [
    "properties.defaultHostName",
    "properties.customDomainVerificationId",
    "properties.inboundIpAddress",
  ]

  # Whichever of the two app blocks below exists.
  azure_web_app = one(concat(azapi_resource.web_app, azapi_resource.web_app_apex))
}

// terraform-docs-ignore
data "azurerm_service_plan" "platform" {
  count               = var.azure_enabled ? 1 : 0
  name                = "incubator"
  resource_group_name = "platform"
}

# The two blocks are identical except for prevent_destroy, which can't come from a variable.
# See "Apex domains" in main.tf's header.
resource "azapi_resource" "web_app" {
  count     = var.azure_enabled && !var.azure_apex ? 1 : 0
  type      = "Microsoft.Web/sites@2024-11-01"
  name      = local.azure_web_app_name
  parent_id = local.azure_project.resource_group_id
  location  = local.azure_project.location
  tags      = local.azure_tags

  identity {
    type         = "UserAssigned"
    identity_ids = [local.azure_project.identity_id]
  }

  body                   = local.azure_web_app_body
  response_export_values = local.azure_web_app_exports

  lifecycle {
    precondition {
      condition     = length(local.azure_web_app_name) <= 60
      error_message = "Web App name ${local.azure_web_app_name} is longer than 60 characters."
    }
  }
}

resource "azapi_resource" "web_app_apex" {
  count     = var.azure_enabled && var.azure_apex ? 1 : 0
  type      = "Microsoft.Web/sites@2024-11-01"
  name      = local.azure_web_app_name
  parent_id = local.azure_project.resource_group_id
  location  = local.azure_project.location
  tags      = local.azure_tags

  identity {
    type         = "UserAssigned"
    identity_ids = [local.azure_project.identity_id]
  }

  body                   = local.azure_web_app_body
  response_export_values = local.azure_web_app_exports

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = length(local.azure_web_app_name) <= 60
      error_message = "Web App name ${local.azure_web_app_name} is longer than 60 characters."
    }
  }
}

# The application. Sitecontainers can't be tagged.
resource "azapi_resource" "main_container" {
  count     = var.azure_enabled ? 1 : 0
  type      = "Microsoft.Web/sites/sitecontainers@2024-11-01"
  name      = "main"
  parent_id = local.azure_web_app.id

  body = {
    properties = {
      image                       = local.azure_image
      isMain                      = true
      targetPort                  = tostring(var.container_port)
      authType                    = "UserAssigned"
      userManagedIdentityClientId = local.azure_project.identity_client_id
    }
  }
}

# The Azure-to-AWS credential sidecar (utilities/azure-aws-oidc-sidecar/README.md). It
# listens on 127.0.0.1 only.
resource "azapi_resource" "sidecar_container" {
  count     = local.azure_sidecar_enabled ? 1 : 0
  type      = "Microsoft.Web/sites/sitecontainers@2024-11-01"
  name      = "aws-credentials"
  parent_id = local.azure_web_app.id

  body = {
    properties = {
      image                       = local.azure_sidecar_image
      isMain                      = false
      targetPort                  = tostring(local.azure_sidecar_port)
      authType                    = "UserAssigned"
      userManagedIdentityClientId = local.azure_project.identity_client_id
    }
  }
}

# Container logs to the app's file system, kept for azure_log_retention_days. On Linux the
# container's stdout and stderr are governed by the httpLogs file system setting. Config
# can only be updated, never deleted, hence azapi_update_resource.
resource "azapi_update_resource" "logs" {
  count     = var.azure_enabled ? 1 : 0
  type      = "Microsoft.Web/sites/config@2024-11-01"
  name      = "logs"
  parent_id = local.azure_web_app.id

  body = {
    properties = {
      applicationLogs = {
        fileSystem = { level = "Information" }
      }
      httpLogs = {
        fileSystem = {
          enabled         = true
          retentionInDays = var.azure_log_retention_days
          retentionInMb   = 35
        }
      }
    }
  }
}

# No username/password publishing over FTP or to the SCM site; deploys restart the app
# with an Entra identity instead.
resource "azapi_update_resource" "basic_auth_off" {
  for_each  = var.azure_enabled ? toset(["ftp", "scm"]) : toset([])
  type      = "Microsoft.Web/sites/basicPublishingCredentialsPolicies@2024-11-01"
  name      = each.key
  parent_id = local.azure_web_app.id

  body = {
    properties = { allow = false }
  }
}

resource "azurerm_role_assignment" "web_app_ci" {
  count                = var.azure_enabled ? length(var.azure_ci_principal_ids) : 0
  scope                = local.azure_web_app.id
  role_definition_name = "Website Contributor"
  principal_id         = var.azure_ci_principal_ids[count.index]
  principal_type       = "ServicePrincipal"
}
