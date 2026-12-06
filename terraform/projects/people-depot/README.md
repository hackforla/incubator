<!-- BEGIN_TF_DOCS -->
## Requirements

No requirements.

## Providers

| Name | Version |
|------|---------|
| <a name="provider_random"></a> [random](#provider\_random) | n/a |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_azure"></a> [azure](#module\_azure) | ../../modules/azure-project | n/a |
| <a name="module_backend_dev_api_secret"></a> [backend\_dev\_api\_secret](#module\_backend\_dev\_api\_secret) | ../../modules/secret | n/a |
| <a name="module_backend_dev_service"></a> [backend\_dev\_service](#module\_backend\_dev\_service) | ../../modules/container | n/a |
| <a name="module_dev_database"></a> [dev\_database](#module\_dev\_database) | ../../modules/database | n/a |
| <a name="module_dev_dns_entry"></a> [dev\_dns\_entry](#module\_dev\_dns\_entry) | ../../modules/dns-entry | n/a |
| <a name="module_people_depot_cicd"></a> [people\_depot\_cicd](#module\_people\_depot\_cicd) | ../../modules/cicd_integration | n/a |
| <a name="module_people_depot_ecr_backend"></a> [people\_depot\_ecr\_backend](#module\_people\_depot\_ecr\_backend) | ../../modules/ecr | n/a |
| <a name="module_shared_user_pool_access"></a> [shared\_user\_pool\_access](#module\_shared\_user\_pool\_access) | ../../modules/shared-user-pool-access | n/a |

## Resources

| Name | Type |
|------|------|
| [random_password.cookie_key](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_shared_user_pool_arn"></a> [shared\_user\_pool\_arn](#input\_shared\_user\_pool\_arn) | ARN of the shared Cognito user pool | `string` | n/a | yes |
| <a name="input_shared_user_pool_id"></a> [shared\_user\_pool\_id](#input\_shared\_user\_pool\_id) | id of the shared Cognito user pool | `string` | n/a | yes |
| <a name="input_vrms_zone_id"></a> [vrms\_zone\_id](#input\_vrms\_zone\_id) | the vrms.io hosted zone id, owned by the vrms project | `string` | n/a | yes |

## Outputs

No outputs.
<!-- END_TF_DOCS -->