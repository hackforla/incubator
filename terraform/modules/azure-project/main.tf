/**
 * # azure-project
 *
 * The per-project base for hosting a project on Azure: the pieces that have no AWS
 * counterpart in the other modules. One call per project, shared by all of its
 * environments. It creates:
 *
 * 1. A resource group named after the project (e.g. `civic-tech-index`), in the same
 *    region as the shared `platform` resource group. The project's other Azure resources
 *    live in it, and access for people is granted at its scope.
 * 2. A user-assigned managed identity named after the project, which the project's Web
 *    Apps run as. It can pull the project's images and read the project's Key Vault.
 * 3. A Key Vault, `hfla-<project>`, using Azure RBAC. Secrets are written into it by the
 *    `secret` module (with `azure_enabled = true` and this module's `key_vault_id`).
 *
 * The project's CI identity is created by `cicd_integration` with `azure_enabled = true`,
 * in this module's resource group.
 *
 * ## Registry access
 *
 * The shared registry (`hflaincubator`, in `platform`) uses repository permissions, so
 * `AcrPull` does nothing there. The project identity gets Container Registry Repository
 * Reader conditioned on the repository name starting with `<project>/` or `utilities/`.
 * Repositories are named `<project>/<type>` (e.g. `vrms/backend`); `utilities/` holds the
 * incubator's own shared images, such as the credential sidecar, which every project's apps
 * have to be able to pull. The trailing slash in the condition matters: without it `vrms`
 * would also match `vrms-something/`. Never assign this role without a condition, which
 * makes it registry-wide.
 *
 * ## Shared pieces are looked up by name
 *
 * The `platform` resource group, the registry and the `incubator-tf-apply` identity are
 * read with data sources rather than passed in, so a project needs no wiring from the
 * root module. They are created by `terraform/platform/` and by hackforla/devops-security.
 */

locals {
  # No project tag, unlike AWS: the resource group is the project boundary in Azure, for
  # permissions and for cost.
  tags = {
    managed-by = "terraform-incubator"
  }
}

// terraform-docs-ignore
data "azurerm_client_config" "current" {}

// terraform-docs-ignore
data "azurerm_resource_group" "platform" {
  name = "platform"
}

// terraform-docs-ignore
data "azurerm_container_registry" "platform" {
  name                = "hflaincubator"
  resource_group_name = data.azurerm_resource_group.platform.name
}

# The identity this repo's Terraform applies as, created by hackforla/devops-security.
// terraform-docs-ignore
data "azurerm_user_assigned_identity" "incubator_tf_apply" {
  name                = "incubator-tf-apply"
  resource_group_name = "incubator-ci"
}

resource "azurerm_resource_group" "this" {
  name     = var.project_name
  location = data.azurerm_resource_group.platform.location
  tags     = local.tags
}

resource "azurerm_user_assigned_identity" "app" {
  name                = var.project_name
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  tags                = local.tags
}

resource "azurerm_role_assignment" "registry_app_pull" {
  scope                = data.azurerm_container_registry.platform.id
  role_definition_name = "Container Registry Repository Reader"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
  principal_type       = "ServicePrincipal"
  condition_version    = "2.0"
  condition            = <<-EOT
    (
      (
        !(ActionMatches{'Microsoft.ContainerRegistry/registries/repositories/content/read'})
        AND !(ActionMatches{'Microsoft.ContainerRegistry/registries/repositories/metadata/read'})
      )
      OR
      (
        @Request[Microsoft.ContainerRegistry/registries/repositories:name] StringStartsWithIgnoreCase '${var.project_name}/'
        OR
        @Request[Microsoft.ContainerRegistry/registries/repositories:name] StringStartsWithIgnoreCase 'utilities/'
      )
    )
  EOT
}

# ---------------------------------------------------------------------------
# Key Vault
# ---------------------------------------------------------------------------

# Azure RBAC, not access policies, like the platform vault. incubator-tf-plan reads
# secrets through its subscription-wide Key Vault Secrets User role
# (hackforla/devops-security#238), so plans need nothing granted here.
resource "azurerm_key_vault" "this" {
  name                       = "hfla-${var.project_name}" # globally unique, at most 24 characters
  resource_group_name        = azurerm_resource_group.this.name
  location                   = azurerm_resource_group.this.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  tags                       = local.tags
}

resource "azurerm_role_assignment" "vault_app_read" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
  principal_type       = "ServicePrincipal"
}

# Lets incubator-tf-apply write the project's secrets (the secret module).
resource "azurerm_role_assignment" "vault_apply_write" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_user_assigned_identity.incubator_tf_apply.principal_id
  principal_type       = "ServicePrincipal"
}

# A fresh role assignment takes a minute or two to take effect, and writing a secret
# before then fails with 403 on the first apply. The key_vault_id output depends on this,
# so every secret written into the vault waits for it. The trigger makes the wait happen
# again whenever the assignment is recreated (e.g. with the vault), not only the first time.
resource "time_sleep" "vault_apply_write" {
  create_duration = "120s"
  triggers = {
    role_assignment_id = azurerm_role_assignment.vault_apply_write.id
  }
}

# ---------------------------------------------------------------------------
# Access for people
# ---------------------------------------------------------------------------

resource "azurerm_role_assignment" "people" {
  for_each             = var.role_assignments
  scope                = azurerm_resource_group.this.id
  role_definition_name = each.value.role_definition_name
  principal_id         = each.value.principal_id
  principal_type       = each.value.principal_type
}
