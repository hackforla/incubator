/**
 * # azure-router
 *
 * Splits one hostname's traffic between several Web Apps by path, which App Service can't do
 * itself. On AWS the load balancer's listener rules did this; on Azure each app has its own
 * hostname, so a project whose frontend and backend share one (VRMS: `/api/*` to the backend,
 * everything else to the frontend) puts this router in front and binds the hostname to it.
 * Built for hackforla/incubator#320.
 *
 * It creates one Linux Web App, `hfla-<project>-router-<environment>`, on the shared App Service
 * plan, running `utilities/nginx-router` (see `utilities/nginx-router/README.md`). Its nginx
 * config is rendered from `router.conf.tftpl` into the `ROUTER_CONF` app setting, so a routing
 * change is a Terraform change that restarts the app; no storage account or mount is involved.
 *
 * Each route proxies over HTTPS to an upstream's `<name>.azurewebsites.net` hostname, with that
 * name as the `Host` header and the TLS server name, because App Service routes by hostname. The
 * upstream is resolved at request time, so it can change address without a router restart.
 * Routes are matched as nginx prefix locations: list them in any order, the longest matching
 * prefix wins, and `/` catches everything else.
 *
 * Bind the hostname with the `dns-entry` module, passing this module's `azure_web_app` output.
 *
 * The router has no credential sidecar: it calls nothing in AWS (decided for #320). It runs as
 * the project's identity, which can pull `utilities/` images from the shared registry.
 *
 * Set `apex = true` for a router that serves an apex domain, whose A record points at the app's
 * inbound IP; the app is then created from a second, identical block carrying `prevent_destroy`,
 * as the `container` module does.
 */

locals {
  tags = {
    managed-by = "terraform-incubator"
  }

  web_app_name = "hfla-${var.project_name}-router-${var.environment}"
  image        = "hflaincubator.azurecr.io/utilities/nginx-router:${var.image_tag}"

  router_conf = templatefile("${path.module}/router.conf.tftpl", {
    routes      = var.routes
    health_path = var.health_check_path
  })

  web_app_body = {
    kind = "app,linux"
    properties = {
      # Written exactly as Azure stores it, or every plan shows drift (see the container module).
      serverFarmId              = replace(data.azurerm_service_plan.platform.id, "Microsoft.Web/serverFarms", "Microsoft.Web/serverfarms")
      httpsOnly                 = true
      keyVaultReferenceIdentity = var.azure_project.identity_id
      siteConfig = {
        linuxFxVersion             = "SITECONTAINERS"
        alwaysOn                   = true
        http20Enabled              = true
        minTlsVersion              = "1.2"
        ftpsState                  = "Disabled"
        healthCheckPath            = var.health_check_path
        acrUseManagedIdentityCreds = true
        acrUserManagedIdentityID   = var.azure_project.identity_client_id
        appSettings = [
          { name = "ROUTER_CONF", value = local.router_conf },
        ]
      }
    }
  }

  web_app_exports = [
    "properties.defaultHostName",
    "properties.customDomainVerificationId",
    "properties.inboundIpAddress",
  ]

  web_app = one(concat(azapi_resource.web_app, azapi_resource.web_app_apex))
}

// terraform-docs-ignore
data "azurerm_service_plan" "platform" {
  name                = "incubator"
  resource_group_name = "platform"
}

# The two blocks are identical except for prevent_destroy, which can't come from a variable.
resource "azapi_resource" "web_app" {
  count     = var.apex ? 0 : 1
  type      = "Microsoft.Web/sites@2024-11-01"
  name      = local.web_app_name
  parent_id = var.azure_project.resource_group_id
  location  = var.azure_project.location
  tags      = local.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [var.azure_project.identity_id]
  }

  body                   = local.web_app_body
  response_export_values = local.web_app_exports

  lifecycle {
    precondition {
      condition     = length(local.web_app_name) <= 60
      error_message = "Web App name ${local.web_app_name} is longer than 60 characters."
    }
  }
}

resource "azapi_resource" "web_app_apex" {
  count     = var.apex ? 1 : 0
  type      = "Microsoft.Web/sites@2024-11-01"
  name      = local.web_app_name
  parent_id = var.azure_project.resource_group_id
  location  = var.azure_project.location
  tags      = local.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [var.azure_project.identity_id]
  }

  body                   = local.web_app_body
  response_export_values = local.web_app_exports

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = length(local.web_app_name) <= 60
      error_message = "Web App name ${local.web_app_name} is longer than 60 characters."
    }
  }
}

# nginx. Sitecontainers can't be tagged.
resource "azapi_resource" "main_container" {
  type      = "Microsoft.Web/sites/sitecontainers@2024-11-01"
  name      = "main"
  parent_id = local.web_app.id

  body = {
    properties = {
      image                       = local.image
      isMain                      = true
      targetPort                  = "80"
      authType                    = "UserAssigned"
      userManagedIdentityClientId = var.azure_project.identity_client_id
    }
  }
}

# nginx's access and error logs go to the container's stdout and stderr, kept for
# log_retention_days.
resource "azapi_update_resource" "logs" {
  type      = "Microsoft.Web/sites/config@2024-11-01"
  name      = "logs"
  parent_id = local.web_app.id

  body = {
    properties = {
      applicationLogs = {
        fileSystem = { level = "Information" }
      }
      httpLogs = {
        fileSystem = {
          enabled         = true
          retentionInDays = var.log_retention_days
          retentionInMb   = 35
        }
      }
    }
  }
}

resource "azapi_update_resource" "basic_auth_off" {
  for_each  = toset(["ftp", "scm"])
  type      = "Microsoft.Web/sites/basicPublishingCredentialsPolicies@2024-11-01"
  name      = each.key
  parent_id = local.web_app.id

  body = {
    properties = { allow = false }
  }
}
