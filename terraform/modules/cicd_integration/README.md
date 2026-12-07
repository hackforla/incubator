<!-- BEGIN_TF_DOCS -->
# cicd-integration

Gives a project's GitHub Actions a way to deploy to the incubator's Azure platform without a
stored secret: a user-assigned managed identity, `<project>-ci`, in the project's resource
group (`azure_resource_group_name` and `azure_location`, from the `azure-project` module).
They are passed in rather than looked up, so the group can be created in the same apply. Jobs
log in as it with `azure/login`, using the `azure_client_id` output as `client-id`. It has:

1. A federated credential that trusts any branch of `hackforla/<repository_name>`, and also
   checks the repository's numeric ID (`repository_id`) and the hackforla organization's ID. A
   deleted-and-recreated repository with the same name, or the repository transferred out of
   hackforla, can't log in. The repository name must be spelt exactly as GitHub spells it,
   because it is matched against the token's `sub`.
2. Container Registry Repository Writer on the shared registry, conditioned on the repository
   name starting with `<project>/`. Repositories are named `<project>/<type>` (e.g.
   `vrms/backend`). The trailing slash matters: without it `vrms` would also match
   `vrms-something/`.

Rights to restart the project's Web Apps are granted per app, where the app is created (the
`container` module's `azure_ci_principal_ids`).

Until hackforla/incubator#323 the module also created an AWS IAM role, `incubator-cicd-<project>`,
for deploying to ECR and ECS. That platform is gone, so the role went with it.

## Requirements

No requirements.

## Providers

| Name | Version |
|------|---------|
| <a name="provider_azapi"></a> [azapi](#provider\_azapi) | n/a |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [azapi_resource.ci_federated_credential](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azurerm_role_assignment.registry_push](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_user_assigned_identity.ci](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/user_assigned_identity) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_azure_location"></a> [azure\_location](#input\_azure\_location) | The project's Azure region, the `location` output of the `azure-project` module. | `string` | n/a | yes |
| <a name="input_azure_resource_group_name"></a> [azure\_resource\_group\_name](#input\_azure\_resource\_group\_name) | The project's Azure resource group, the `resource_group_name` output of the `azure-project` module. | `string` | n/a | yes |
| <a name="input_project_name"></a> [project\_name](#input\_project\_name) | HfLA project name (vrms, home-unite-us, etc) | `string` | n/a | yes |
| <a name="input_repository_id"></a> [repository\_id](#input\_repository\_id) | GitHub's numeric ID for the repository, checked by the federated credential. Get it with `gh api repos/hackforla/<repo> --jq .id`. | `string` | n/a | yes |
| <a name="input_repository_name"></a> [repository\_name](#input\_repository\_name) | GitHub repository name, without any organizations or prefix - for example, `HomeUniteUs` | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_azure_client_id"></a> [azure\_client\_id](#output\_azure\_client\_id) | Client ID of the CI identity, for the `client-id` input of `azure/login`. |
| <a name="output_azure_principal_id"></a> [azure\_principal\_id](#output\_azure\_principal\_id) | Principal ID of the CI identity, for granting it rights on the project's Web Apps. |
<!-- END_TF_DOCS -->