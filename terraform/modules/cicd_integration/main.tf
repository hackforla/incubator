/**
 * # cicd-integration
 *
 * This module sets up permissions for GitHub actions to perform actions within
 * AWS, without the use of an IAM access key.
 *
 * Once this module is set up in a project, jobs can use the `aws-actions/configure-aws-credentials`
 * step with `role-to-assume` as `arn:aws:iam::035866691871:role/incubator-cicd-(project name)`
 *
 * The role can push images to, and redeploy, only the ECR repositories and ECS services
 * whose `project` tag matches the project name.
 *
 * ## Azure
 *
 * `aws_enabled` (default `true`) and `azure_enabled` (default `false`) choose which halves
 * exist, so a project can run on both clouds while it migrates and drop AWS afterwards.
 * Turning `aws_enabled` off destroys the IAM role, which breaks any workflow still deploying
 * to AWS.
 *
 * With `azure_enabled`, the module also creates a user-assigned managed identity,
 * `<project>-ci`, in the project's resource group (`azure_resource_group_name` and
 * `azure_location`, from the `azure-project` module). They are passed in rather than
 * looked up, so the group can be created in the same apply. Jobs log in as it with `azure/login`, using the
 * `azure_client_id` output as `client-id`. It has:
 *
 * 1. A federated credential that trusts any branch of `hackforla/<repository_name>`, as the
 *    AWS role does, and also checks the repository's numeric ID (`repository_id`) and the
 *    hackforla organization's ID. A deleted-and-recreated repository with the same name, or
 *    the repository transferred out of hackforla, can't log in. The repository name must be
 *    spelt exactly as GitHub spells it, because it is matched against the token's `sub`.
 * 2. Container Registry Repository Writer on the shared registry, conditioned on the
 *    repository name starting with `<project>/`, the Azure counterpart of the `EcrPush`
 *    statement below. Repositories are named `<project>/<type>` (e.g. `vrms/backend`). The
 *    trailing slash matters: without it `vrms` would also match `vrms-something/`.
 *
 * Rights to restart the project's Web Apps are granted per app, where the app is created.
 */

// terraform-docs-ignore
data "aws_caller_identity" "current" {
  count = var.aws_enabled ? 1 : 0
}

resource "aws_iam_role" "builder" {
  count = var.aws_enabled ? 1 : 0

  name = "incubator-cicd-${var.project_name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = "arn:aws:iam::${data.aws_caller_identity.current[0].account_id}:oidc-provider/token.actions.githubusercontent.com"
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" : "sts.amazonaws.com"
          }

          StringLike = {
            "token.actions.githubusercontent.com:sub" : "repo:hackforla/${var.repository_name}:ref:refs/heads/*",
          }
        }
      }
    ]
  })

  tags = {
    project = var.project_name
  }
}

// ECR and ECS are scoped by the resource's project tag rather than by name, because names
// do not follow the project name (home-unite-us's production repository is `homeuniteus`).
// The project name is interpolated here rather than read from ${aws:PrincipalTag/project},
// so the scope does not depend on the role's own tag staying correct.
resource "aws_iam_policy" "builder" {
  count = var.aws_enabled ? 1 : 0

  name        = "incubator-cicd-${var.project_name}"
  description = "CI/CD for ${var.project_name}: push images and redeploy services tagged with project ${var.project_name}"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Account-level action: it supports no resource ARN and no condition keys, so it
        # cannot be scoped. The token grants nothing by itself.
        Sid      = "EcrAuthToken"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Sid    = "EcrPush"
        Effect = "Allow"
        Action = [
          "ecr:CompleteLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:InitiateLayerUpload",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchCheckLayerAvailability",
          "ecr:PutImage",
          "ecr:BatchGetImage",
        ]
        Resource = "arn:aws:ecr:us-west-2:${data.aws_caller_identity.current[0].account_id}:repository/*"
        Condition = {
          StringEquals = { "aws:ResourceTag/project" = var.project_name }
        }
      },
      {
        Sid    = "DeployService"
        Effect = "Allow"
        Action = [
          "ecs:UpdateService",
          "ecs:DescribeServices",
        ]
        Resource = "arn:aws:ecs:us-west-2:${data.aws_caller_identity.current[0].account_id}:service/incubator-prod/*"
        Condition = {
          StringEquals = { "aws:ResourceTag/project" = var.project_name }
        }
      },
    ]
  })

  tags = {
    project = var.project_name
  }
}

resource "aws_iam_role_policy_attachment" "this" {
  count = var.aws_enabled ? 1 : 0

  role       = aws_iam_role.builder[0].name
  policy_arn = aws_iam_policy.builder[0].arn
}

# ---------------------------------------------------------------------------
# Azure
# ---------------------------------------------------------------------------

locals {
  # No project tag, unlike AWS: the resource group is the project boundary in Azure.
  azure_tags = {
    managed-by = "terraform-incubator"
  }

  # GitHub's numeric ID for the hackforla organization (gh api orgs/hackforla --jq .id).
  github_owner_id = "11635254"
}

// terraform-docs-ignore
data "azurerm_container_registry" "platform" {
  count               = var.azure_enabled ? 1 : 0
  name                = "hflaincubator"
  resource_group_name = "platform"
}

resource "azurerm_user_assigned_identity" "ci" {
  count               = var.azure_enabled ? 1 : 0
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
  count     = var.azure_enabled ? 1 : 0
  type      = "Microsoft.ManagedIdentity/userAssignedIdentities/federatedIdentityCredentials@2025-05-31-preview"
  name      = "github-${lower(var.repository_name)}"
  parent_id = azurerm_user_assigned_identity.ci[0].id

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
  count                = var.azure_enabled ? 1 : 0
  scope                = data.azurerm_container_registry.platform[0].id
  role_definition_name = "Container Registry Repository Writer"
  principal_id         = azurerm_user_assigned_identity.ci[0].principal_id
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
