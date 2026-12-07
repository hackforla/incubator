<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | ~> 1.16.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.64.0 |
| <a name="requirement_azapi"></a> [azapi](#requirement\_azapi) | ~> 2.14.0 |
| <a name="requirement_azuread"></a> [azuread](#requirement\_azuread) | ~> 3.10.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | ~> 5.15.0 |
| <a name="requirement_postgresql"></a> [postgresql](#requirement\_postgresql) | 1.25.0 |
| <a name="requirement_time"></a> [time](#requirement\_time) | ~> 0.14.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.64.0 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_access-the-data"></a> [access-the-data](#module\_access-the-data) | ./projects/access-the-data | n/a |
| <a name="module_ballotnav"></a> [ballotnav](#module\_ballotnav) | ./projects/ballotnav | n/a |
| <a name="module_civic-tech-index"></a> [civic-tech-index](#module\_civic-tech-index) | ./projects/civic-tech-index | n/a |
| <a name="module_civic-tech-jobs"></a> [civic-tech-jobs](#module\_civic-tech-jobs) | ./projects/civic-tech-jobs | n/a |
| <a name="module_food-oasis"></a> [food-oasis](#module\_food-oasis) | ./projects/food-oasis | n/a |
| <a name="module_home-unite-us"></a> [home-unite-us](#module\_home-unite-us) | ./projects/home-unite-us | n/a |
| <a name="module_people-depot"></a> [people-depot](#module\_people-depot) | ./projects/people-depot | n/a |
| <a name="module_platform"></a> [platform](#module\_platform) | ./platform | n/a |
| <a name="module_three-eleven-data"></a> [three-eleven-data](#module\_three-eleven-data) | ./projects/311-data | n/a |
| <a name="module_vrms"></a> [vrms](#module\_vrms) | ./projects/vrms | n/a |

## Resources

| Name | Type |
|------|------|
| [aws_cognito_user_pool.shared](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cognito_user_pool) | resource |
| [aws_cognito_user_pool_domain.shared](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cognito_user_pool_domain) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_azure_pgpassword"></a> [azure\_pgpassword](#input\_azure\_pgpassword) | Password for azure\_pguser. Unset (CI): the admin password Terraform generated and holds in state. | `string` | `null` | no |
| <a name="input_azure_pguser"></a> [azure\_pguser](#input\_azure\_pguser) | Login the postgresql.azure provider connects to the shared Azure PostgreSQL server as. Unset (CI): the server's admin. Contributors running plan locally set terraform\_plan. | `string` | `null` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_azure_aws_credential_audience_client_id"></a> [azure\_aws\_credential\_audience\_client\_id](#output\_azure\_aws\_credential\_audience\_client\_id) | Client ID of the Entra app registration Azure apps request as the audience when exchanging their identity for AWS credentials. |
<!-- END_TF_DOCS -->