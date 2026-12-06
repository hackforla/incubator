<!-- BEGIN_TF_DOCS -->
## Requirements

No requirements.

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | n/a |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_azure"></a> [azure](#module\_azure) | ../../modules/azure-project | n/a |
| <a name="module_backend_dev_service"></a> [backend\_dev\_service](#module\_backend\_dev\_service) | ../../modules/container | n/a |
| <a name="module_backend_prod_service"></a> [backend\_prod\_service](#module\_backend\_prod\_service) | ../../modules/container | n/a |
| <a name="module_certificate"></a> [certificate](#module\_certificate) | ../../modules/acm-certificate | n/a |
| <a name="module_cicd"></a> [cicd](#module\_cicd) | ../../modules/cicd_integration | n/a |
| <a name="module_custom_request_header_secret"></a> [custom\_request\_header\_secret](#module\_custom\_request\_header\_secret) | ../../modules/secret | n/a |
| <a name="module_dev_database_url_secret"></a> [dev\_database\_url\_secret](#module\_dev\_database\_url\_secret) | ../../modules/secret | n/a |
| <a name="module_dev_dns_entry"></a> [dev\_dns\_entry](#module\_dev\_dns\_entry) | ../../modules/dns-entry | n/a |
| <a name="module_dev_router"></a> [dev\_router](#module\_dev\_router) | ../../modules/azure-router | n/a |
| <a name="module_ecr_backend"></a> [ecr\_backend](#module\_ecr\_backend) | ../../modules/ecr | n/a |
| <a name="module_ecr_frontend"></a> [ecr\_frontend](#module\_ecr\_frontend) | ../../modules/ecr | n/a |
| <a name="module_frontend_dev_service"></a> [frontend\_dev\_service](#module\_frontend\_dev\_service) | ../../modules/container | n/a |
| <a name="module_frontend_prod_service"></a> [frontend\_prod\_service](#module\_frontend\_prod\_service) | ../../modules/container | n/a |
| <a name="module_gmail_client_id_secret"></a> [gmail\_client\_id\_secret](#module\_gmail\_client\_id\_secret) | ../../modules/secret | n/a |
| <a name="module_gmail_refresh_token_secret"></a> [gmail\_refresh\_token\_secret](#module\_gmail\_refresh\_token\_secret) | ../../modules/secret | n/a |
| <a name="module_gmail_secret_id_secret"></a> [gmail\_secret\_id\_secret](#module\_gmail\_secret\_id\_secret) | ../../modules/secret | n/a |
| <a name="module_mailhog_password_secret"></a> [mailhog\_password\_secret](#module\_mailhog\_password\_secret) | ../../modules/secret | n/a |
| <a name="module_mailhog_user_secret"></a> [mailhog\_user\_secret](#module\_mailhog\_user\_secret) | ../../modules/secret | n/a |
| <a name="module_prod_apex_dns"></a> [prod\_apex\_dns](#module\_prod\_apex\_dns) | ../../modules/dns-entry | n/a |
| <a name="module_prod_database_url_secret"></a> [prod\_database\_url\_secret](#module\_prod\_database\_url\_secret) | ../../modules/secret | n/a |
| <a name="module_prod_router"></a> [prod\_router](#module\_prod\_router) | ../../modules/azure-router | n/a |
| <a name="module_prod_www_dns"></a> [prod\_www\_dns](#module\_prod\_www\_dns) | ../../modules/dns-entry | n/a |
| <a name="module_shared_user_pool_access"></a> [shared\_user\_pool\_access](#module\_shared\_user\_pool\_access) | ../../modules/shared-user-pool-access | n/a |
| <a name="module_slack_bot_token_secret"></a> [slack\_bot\_token\_secret](#module\_slack\_bot\_token\_secret) | ../../modules/secret | n/a |
| <a name="module_slack_client_secret_secret"></a> [slack\_client\_secret\_secret](#module\_slack\_client\_secret\_secret) | ../../modules/secret | n/a |
| <a name="module_slack_oauth_token_secret"></a> [slack\_oauth\_token\_secret](#module\_slack\_oauth\_token\_secret) | ../../modules/secret | n/a |
| <a name="module_slack_signing_secret_secret"></a> [slack\_signing\_secret\_secret](#module\_slack\_signing\_secret\_secret) | ../../modules/secret | n/a |

## Resources

| Name | Type |
|------|------|
| [aws_route53_zone.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_zone) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_shared_user_pool_arn"></a> [shared\_user\_pool\_arn](#input\_shared\_user\_pool\_arn) | ARN of the shared Cognito user pool | `string` | n/a | yes |
| <a name="input_shared_user_pool_id"></a> [shared\_user\_pool\_id](#input\_shared\_user\_pool\_id) | id of the shared Cognito user pool | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_zone_id"></a> [zone\_id](#output\_zone\_id) | the vrms.io hosted zone id, for records owned by other projects |
<!-- END_TF_DOCS -->