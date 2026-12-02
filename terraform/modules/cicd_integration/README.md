<!-- BEGIN_TF_DOCS -->
# cicd-integration

This module sets up permissions for GitHub actions to perform actions within
AWS, without the use of an IAM access key.

Once this module is set up in a project, jobs can use the `aws-actions/configure-aws-credentials`
step with `role-to-assume` as `arn:aws:iam::035866691871:role/incubator-cicd-(project name)`

The role can push images to, and redeploy, only the ECR repositories and ECS services
whose `project` tag matches the project name.

## Azure

`aws_enabled` (default `true`) and `azure_enabled` (default `false`) choose which halves
exist, so a project can run on both clouds while it migrates and drop AWS afterwards.
Turning `aws_enabled` off destroys the IAM role, which breaks any workflow still deploying
to AWS.

With `azure_enabled`, the module also creates a user-assigned managed identity,
`<project>-ci`, in the project's resource group (`azure_resource_group_name` and
`azure_location`, from the `azure-project` module). They are passed in rather than
looked up, so the group can be created in the same apply. Jobs log in as it with `azure/login`, using the
`azure_client_id` output as `client-id`. It has:

1. A federated credential that trusts any branch of `hackforla/<repository_name>`, as the
   AWS role does, and also checks the repository's numeric ID (`repository_id`) and the
   hackforla organization's ID. A deleted-and-recreated repository with the same name, or
   the repository transferred out of hackforla, can't log in. The repository name must be
   spelt exactly as GitHub spells it, because it is matched against the token's `sub`.
2. Container Registry Repository Writer on the shared registry, conditioned on the
   repository name starting with `<project>/`, the Azure counterpart of the `EcrPush`
   statement below. Repositories are named `<project>/<type>` (e.g. `vrms/backend`). The
   trailing slash matters: without it `vrms` would also match `vrms-something/`.

Rights to restart the project's Web Apps are granted per app, where the app is created.

## Requirements

No requirements.

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | n/a |
| <a name="provider_azapi"></a> [azapi](#provider\_azapi) | n/a |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_iam_policy.builder](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_policy) | resource |
| [aws_iam_role.builder](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy_attachment.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [azapi_resource.ci_federated_credential](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azurerm_role_assignment.registry_push](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_user_assigned_identity.ci](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/user_assigned_identity) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_aws_enabled"></a> [aws\_enabled](#input\_aws\_enabled) | Create the AWS IAM role for GitHub Actions. Turning it off destroys the role. | `bool` | `true` | no |
| <a name="input_azure_enabled"></a> [azure\_enabled](#input\_azure\_enabled) | Create the Azure CI identity. Needs `repository_id`, `azure_resource_group_name` and `azure_location`. | `bool` | `false` | no |
| <a name="input_azure_location"></a> [azure\_location](#input\_azure\_location) | The project's Azure region, the `location` output of the `azure-project` module. Only used with `azure_enabled`. | `string` | `null` | no |
| <a name="input_azure_resource_group_name"></a> [azure\_resource\_group\_name](#input\_azure\_resource\_group\_name) | The project's Azure resource group, the `resource_group_name` output of the `azure-project` module. Only used with `azure_enabled`. | `string` | `null` | no |
| <a name="input_project_name"></a> [project\_name](#input\_project\_name) | HfLA project name (vrms, home-unite-us, etc) | `string` | n/a | yes |
| <a name="input_repository_id"></a> [repository\_id](#input\_repository\_id) | GitHub's numeric ID for the repository, checked by the Azure federated credential. Get it with `gh api repos/hackforla/<repo> --jq .id`. Only used with `azure_enabled`. | `string` | `null` | no |
| <a name="input_repository_name"></a> [repository\_name](#input\_repository\_name) | GitHub repository name, without any organizations or prefix - for example, `HomeUniteUs` | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_azure_client_id"></a> [azure\_client\_id](#output\_azure\_client\_id) | Client ID of the Azure CI identity, for the `client-id` input of `azure/login`. Null when `azure_enabled` is false. |
| <a name="output_azure_principal_id"></a> [azure\_principal\_id](#output\_azure\_principal\_id) | Principal ID of the Azure CI identity, for granting it rights on the project's Web Apps. Null when `azure_enabled` is false. |
| <a name="output_role_arn"></a> [role\_arn](#output\_role\_arn) | IAM role ARN, for the `role-to-assume` input of `aws-actions/configure-aws-credentials`. Null when `aws_enabled` is false. |
| <a name="output_role_name"></a> [role\_name](#output\_role\_name) | IAM role name that will be assumed by GitHub actions when running. Null when `aws_enabled` is false. |
<!-- END_TF_DOCS -->