<!-- BEGIN_TF_DOCS -->
# azure-project

The per-project base for hosting a project on Azure: the pieces that have no AWS
counterpart in the other modules. One call per project, shared by all of its
environments. It creates:

1. A resource group named after the project (e.g. `civic-tech-index`), in the same
   region as the shared `platform` resource group. The project's other Azure resources
   live in it, and access for people is granted at its scope.
2. A user-assigned managed identity named after the project, which the project's Web
   Apps run as. It can pull the project's images and read the project's Key Vault.
3. A Key Vault, `hfla-<project>`, using Azure RBAC. Secrets are written into it by the
   `secret` module (with `azure_enabled = true` and this module's `key_vault_id`).

The project's CI identity is created by `cicd_integration` with `azure_enabled = true`,
in this module's resource group.

## Registry access

The shared registry (`hflaincubator`, in `platform`) uses repository permissions, so
`AcrPull` does nothing there. The project identity gets Container Registry Repository
Reader conditioned on the repository name starting with `<project>/` or `utilities/`.
Repositories are named `<project>/<type>` (e.g. `vrms/backend`); `utilities/` holds the
incubator's own shared images, such as the credential sidecar, which every project's apps
have to be able to pull. The trailing slash in the condition matters: without it `vrms`
would also match `vrms-something/`. Never assign this role without a condition, which
makes it registry-wide.

## Shared pieces are looked up by name

The `platform` resource group, the registry and the `incubator-tf-apply` identity are
read with data sources rather than passed in, so a project needs no wiring from the
root module. They are created by `terraform/platform/` and by hackforla/devops-security.

## Requirements

No requirements.

## Providers

| Name | Version |
|------|---------|
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | n/a |
| <a name="provider_time"></a> [time](#provider\_time) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [azurerm_key_vault.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/key_vault) | resource |
| [azurerm_resource_group.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group) | resource |
| [azurerm_role_assignment.people](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_role_assignment.registry_app_pull](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_role_assignment.vault_app_read](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_role_assignment.vault_apply_write](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_user_assigned_identity.app](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/user_assigned_identity) | resource |
| [time_sleep.vault_apply_write](https://registry.terraform.io/providers/hashicorp/time/latest/docs/resources/sleep) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_project_name"></a> [project\_name](#input\_project\_name) | HfLA project name from the tag standard (vrms, home-unite-us, civic-tech-index, etc). It names the resource group, the identity, the Key Vault and the registry repository prefix. | `string` | n/a | yes |
| <a name="input_role_assignments"></a> [role\_assignments](#input\_role\_assignments) | Extra role assignments at the project's resource group scope, for people or groups, keyed by any stable name. For example `{ leads = { principal_id = "...", role_definition_name = "Reader", principal_type = "Group" } }`. | <pre>map(object({<br/>    principal_id         = string<br/>    role_definition_name = string<br/>    principal_type       = optional(string)<br/>  }))</pre> | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_identity_client_id"></a> [identity\_client\_id](#output\_identity\_client\_id) | Client ID of the identity the project's Web Apps run as. |
| <a name="output_identity_id"></a> [identity\_id](#output\_identity\_id) | Resource ID of the identity the project's Web Apps run as. |
| <a name="output_identity_principal_id"></a> [identity\_principal\_id](#output\_identity\_principal\_id) | Principal ID of the identity the project's Web Apps run as. AWS roles for the credential sidecar check it as the token's `sub`. |
| <a name="output_key_vault_id"></a> [key\_vault\_id](#output\_key\_vault\_id) | ID of the project's Key Vault. Pass it to the `secret` module as `key_vault_id`. |
| <a name="output_key_vault_name"></a> [key\_vault\_name](#output\_key\_vault\_name) | Name of the project's Key Vault. |
| <a name="output_key_vault_uri"></a> [key\_vault\_uri](#output\_key\_vault\_uri) | URI of the project's Key Vault. |
| <a name="output_location"></a> [location](#output\_location) | Azure region of the project's resources, the same as the shared platform's. Pass it to `cicd_integration` as `azure_location`. |
| <a name="output_resource_group_id"></a> [resource\_group\_id](#output\_resource\_group\_id) | ID of the project's resource group. |
| <a name="output_resource_group_name"></a> [resource\_group\_name](#output\_resource\_group\_name) | Name of the project's resource group. Pass it to `cicd_integration` as `azure_resource_group_name`. |
<!-- END_TF_DOCS -->
