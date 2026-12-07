/**
 * # cicd-integration
 *
 * Gives a project's GitHub Actions a way to deploy to the incubator's Azure platform without a
 * stored secret: a user-assigned managed identity, `<project>-ci`, in the project's resource
 * group (`azure_resource_group_name` and `azure_location`, from the `azure-project` module).
 * They are passed in rather than looked up, so the group can be created in the same apply. Jobs
 * log in as it with `azure/login`, using the `azure_client_id` output as `client-id`. It has:
 *
 * 1. A federated credential that trusts any branch of `hackforla/<repository_name>`, and also
 *    checks the repository's numeric ID (`repository_id`) and the hackforla organization's ID. A
 *    deleted-and-recreated repository with the same name, or the repository transferred out of
 *    hackforla, can't log in. The repository name must be spelt exactly as GitHub spells it,
 *    because it is matched against the token's `sub`.
 * 2. Container Registry Repository Writer on the shared registry, conditioned on the repository
 *    name starting with `<project>/`. Repositories are named `<project>/<type>` (e.g.
 *    `vrms/backend`). The trailing slash matters: without it `vrms` would also match
 *    `vrms-something/`.
 *
 * Rights to restart the project's Web Apps are granted per app, where the app is created (the
 * `container` module's `azure_ci_principal_ids`).
 *
 * Until hackforla/incubator#323 the module also created an AWS IAM role, `incubator-cicd-<project>`,
 * for deploying to ECR and ECS. That platform is gone, so the role went with it.
 */

locals {
  # No project tag: the resource group is the project boundary in Azure.
  azure_tags = {
    managed-by = "terraform-incubator"
  }

  # GitHub's numeric ID for the hackforla organization (gh api orgs/hackforla --jq .id).
  github_owner_id = "11635254"
}

// terraform-docs-ignore
data "azurerm_container_registry" "platform" {
  name                = "hflaincubator"
  resource_group_name = "platform"
}

resource "azurerm_user_assigned_identity" "ci" {
  name                = "${var.project_name}-ci"
  resource_group_name = var.azure_resource_group_name
  location            = var.azure_location
  tags                = local.azure_tags
}

# Flexible federated identity credentials match an expression instead of one exact
# subject. azurerm can't create them yet, so this goes straight to the ARM API, as
# hackforla/devops-security does for incubator's own CI identities. Schema validation is
# off because azapi's bundled schema may not know claimsMatchingExpression. Credentials
# can't be tagged.
resource "azapi_resource" "ci_federated_credential" {
  type      = "Microsoft.ManagedIdentity/userAssignedIdentities/federatedIdentityCredentials@2025-05-31-preview"
  name      = "github-${lower(var.repository_name)}"
  parent_id = azurerm_user_assigned_identity.ci.id

  schema_validation_enabled = false

  body = {
    properties = {
      issuer    = "https://token.actions.githubusercontent.com"
      audiences = ["api://AzureADTokenExchange"]
      claimsMatchingExpression = {
        value           = "claims['sub'] matches 'repo:hackforla/${var.repository_name}:ref:refs/heads/*' and claims['repository_id'] eq '${var.repository_id}' and claims['repository_owner_id'] eq '${local.github_owner_id}'"
        languageVersion = 1
      }
    }
  }
}

# The registry uses repository permissions, so AcrPush does nothing there. Never assign
# this role without the condition, which makes it registry-wide.
resource "azurerm_role_assignment" "registry_push" {
  scope                = data.azurerm_container_registry.platform.id
  role_definition_name = "Container Registry Repository Writer"
  principal_id         = azurerm_user_assigned_identity.ci.principal_id
  principal_type       = "ServicePrincipal"
  condition_version    = "2.0"
  condition            = <<-EOT
    (
      (
        !(ActionMatches{'Microsoft.ContainerRegistry/registries/repositories/content/read'})
        AND !(ActionMatches{'Microsoft.ContainerRegistry/registries/repositories/metadata/read'})
        AND !(ActionMatches{'Microsoft.ContainerRegistry/registries/repositories/content/write'})
        AND !(ActionMatches{'Microsoft.ContainerRegistry/registries/repositories/metadata/write'})
      )
      OR
      (
        @Request[Microsoft.ContainerRegistry/registries/repositories:name] StringStartsWithIgnoreCase '${var.project_name}/'
      )
    )
  EOT
}
