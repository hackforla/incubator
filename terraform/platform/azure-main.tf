# The shared Azure platform every incubator project runs on: one App Service plan, one
# container registry, and the Entra app registration apps use as the audience when they
# exchange their managed identity for AWS credentials. See hackforla/incubator#310 and the
# epic, hackforla/incubator#305.
#
# Everything is in the resource group `platform`, separate from the per-project resource
# groups, so deleting a project's resource group can never take shared pieces with it.
#
# The Azure half of this module lives in files starting with `azure-`; everything else in
# the module is AWS.

locals {
  # The module takes no variables (see main.tf), so it carries its own copy of the root's
  # local.azure_tags. azurerm has no default_tags; the plan workflow fails any taggable
  # Azure resource without managed-by.
  azure_tags = {
    managed-by = "terraform-incubator"
  }

  # Everything shared lives in West Central US, apps and database together: the only
  # region found (2026-12-01) where this subscription can create both a B3 App Service plan
  # and a Burstable PostgreSQL Flexible Server. The others tried, by creating real
  # resources, because the capabilities API lists sizes the create then refuses:
  #   West US 2      - PostgreSQL blocked for the subscription; B1 plans out of capacity
  #   West US 3      - B3 works; Burstable PostgreSQL refused (SkuNotAvailable) in all zones
  #   West US        - Burstable PostgreSQL refused
  #   Central US     - Burstable PostgreSQL works; B3 App Service quota is 0
  #   North Central  - B3 App Service quota is 0
  #   South Central, East US, East US 2 - PostgreSQL blocked for the subscription
  # See hackforla/incubator#307 and #311. Don't move without re-testing both.
  azure_location = "westcentralus"
}

resource "azurerm_resource_group" "platform" {
  name     = "platform"
  location = local.azure_location
  tags     = local.azure_tags
}

# Every project's Web Apps run on this one plan. Recreating it would move the apps and
# could change the inbound IP the apex domains' A records point at, hence prevent_destroy.
# It was lifted only for the move to West Central US (hackforla/incubator#331), while the
# plan was empty.
resource "azurerm_service_plan" "platform" {
  name                = "incubator"
  resource_group_name = azurerm_resource_group.platform.name
  location            = local.azure_location
  os_type             = "Linux"
  sku_name            = "B3"
  tags                = local.azure_tags

  lifecycle {
    prevent_destroy = true
  }
}

# Repositories are named <project>/<type> (e.g. vrms/backend): one per codebase, shared by
# every environment, as in ECR.
#
# role_assignment_mode has to be set at creation. Switching an existing registry
# invalidates every client's token, and Microsoft documents no way back. In this mode
# AcrPull/AcrPush are ignored and access is granted per repository with conditioned
# Container Registry Repository Reader/Writer role assignments.
#
# prevent_destroy, because recreating it loses every image. It was lifted only for the
# move to West Central US (hackforla/incubator#331), while the registry was empty.
resource "azurerm_container_registry" "platform" {
  name                 = "hflaincubator" # globally unique, letters and digits only
  resource_group_name  = azurerm_resource_group.platform.name
  location             = local.azure_location
  sku                  = "Basic"
  admin_enabled        = false
  role_assignment_mode = "AbacRepositoryPermissions"
  tags                 = local.azure_tags

  lifecycle {
    prevent_destroy = true
  }
}

# Lets this repo's CI push the incubator's own shared images, such as the credential
# sidecar (utilities/azure-aws-oidc-sidecar, hackforla/incubator#312), and nothing else.
#
# It goes to incubator-tf-apply because that is the identity this repo's CI already logs
# in as on main; incubator-tf-plan is Reader only. Its Contributor role gives no push
# rights here: in ABAC mode Owner, Contributor and Reader only manage the registry itself.
# The condition limits the role to repositories whose name starts with "utilities/", so
# project repositories (<project>/<type>) stay out of reach. The trailing slash matters:
# without it "utilities" would also match e.g. "utilities-old/...".
resource "azurerm_role_assignment" "registry_utilities_push" {
  scope                = azurerm_container_registry.platform.id
  role_definition_name = "Container Registry Repository Writer"
  principal_id         = data.azurerm_user_assigned_identity.incubator_tf_apply.principal_id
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
        @Request[Microsoft.ContainerRegistry/registries/repositories:name] StringStartsWithIgnoreCase 'utilities/'
      )
    )
  EOT
}

# The audience Azure apps request when exchanging their managed identity token for AWS
# credentials through the credential sidecar (hackforla/incubator#312). AWS trusts tokens
# for this client ID through the IAM OIDC provider in hackforla/devops-security
# (hackforla/devops-security#236). Requesting this audience, not a real Azure API, means
# a token handed to AWS is useless against anything in Azure.
#
# It needs no permissions, secrets or redirect URIs. The service principal has to exist,
# because a managed identity can only request a token for an audience that has one.
# Entra objects can't be tagged.
#
# `owners` is required, on both objects. incubator-tf-apply holds only Graph
# Application.ReadWrite.OwnedBy, which can create an app registration but can manage only
# registrations and service principals it owns, and azuread assigns no owners unless told
# to. Without it the first apply created an ownerless registration, then failed with 403
# creating the service principal (hackforla/incubator#310). The owner is the apply
# identity looked up by name, not the caller: PR plans run as incubator-tf-plan, so a
# "current caller" value would differ between plan and apply. Any Entra object created in
# this repo needs the same.
data "azurerm_user_assigned_identity" "incubator_tf_apply" {
  name                = "incubator-tf-apply"
  resource_group_name = "incubator-ci" # created by hackforla/devops-security
}

resource "azuread_application" "aws_credential_audience" {
  display_name = "incubator-aws-credential-audience"
  description  = "Token audience for Hack for LA incubator apps exchanging their Azure managed identity for AWS credentials. Managed by hackforla/incubator Terraform."
  owners       = [data.azurerm_user_assigned_identity.incubator_tf_apply.principal_id]
}

resource "azuread_service_principal" "aws_credential_audience" {
  client_id   = azuread_application.aws_credential_audience.client_id
  description = "Token audience for the incubator's Azure-to-AWS credential sidecar. Managed by hackforla/incubator Terraform."
  owners      = [data.azurerm_user_assigned_identity.incubator_tf_apply.principal_id]
}
