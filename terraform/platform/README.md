<!-- BEGIN_TF_DOCS -->
# platform

The shared platform every incubator workload runs on, on both clouds.

**AWS:** the VPC and its networking, the ECS cluster and the EC2 capacity behind it, the
load balancer, the security groups no project owns, and the IAM the container instances
and tasks assume.

**Azure** (files starting with `azure-`): the resource group `platform`, the App Service
plan every project's Web Apps run on, the container registry, and the Entra app
registration apps use as the audience when exchanging their identity for AWS
credentials. Created, not adopted, in hackforla/incubator#310.

A singleton, instantiated once from `terraform/main.tf`. It takes no variables and writes
every name as a literal, because the live names do not follow one pattern -- the capacity
provider is `incubator-proc-ec2`, typo included.

Everything on the AWS side was adopted, not created; the `import` blocks are in
`terraform/import.tf`. See hackforla/incubator#184.

Three things are deliberately left unmanaged, because Terraform cannot usefully own them:
the container instances and their EBS volumes (the autoscaling group creates them), the
EventBridge rule `ecs-managed-capacity-provider-rule` (ECS owns it), and two of the three
elastic IPs (the ELB service owns them).

The outputs are not consumed yet. `modules/container` and `database.tf` still hardcode the
cluster name, VPC id, subnet ids, listener arn and role arn; rewiring them is follow-up.

## Requirements

No requirements.

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | n/a |
| <a name="provider_azuread"></a> [azuread](#provider\_azuread) | n/a |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | n/a |
| <a name="provider_random"></a> [random](#provider\_random) | n/a |
| <a name="provider_time"></a> [time](#provider\_time) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_autoscaling_group.ecs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/autoscaling_group) | resource |
| [aws_default_route_table.main](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/default_route_table) | resource |
| [aws_default_security_group.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/default_security_group) | resource |
| [aws_ecs_capacity_provider.ec2](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ecs_capacity_provider) | resource |
| [aws_ecs_cluster.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ecs_cluster) | resource |
| [aws_ecs_cluster_capacity_providers.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ecs_cluster_capacity_providers) | resource |
| [aws_eip.nat](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eip) | resource |
| [aws_iam_instance_profile.ecs_instance](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_instance_profile) | resource |
| [aws_iam_policy.ecs_put_account_settings](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_policy) | resource |
| [aws_iam_role.ecs_instance](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.ecs_task_execution](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy_attachment.ecs_instance_ecs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.ecs_instance_put_account_settings](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.ecs_instance_ssm_core](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.ecs_task_execution_ecs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.ecs_task_execution_ssm](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_internet_gateway.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/internet_gateway) | resource |
| [aws_launch_template.ecs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/launch_template) | resource |
| [aws_lb.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lb) | resource |
| [aws_lb_listener.http](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lb_listener) | resource |
| [aws_lb_listener.https](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lb_listener) | resource |
| [aws_nat_gateway.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/nat_gateway) | resource |
| [aws_route_table.private](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table) | resource |
| [aws_route_table.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table) | resource |
| [aws_route_table_association.private](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table_association) | resource |
| [aws_route_table_association.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table_association) | resource |
| [aws_security_group.alb](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_security_group.database](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_subnet.private](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/subnet) | resource |
| [aws_subnet.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/subnet) | resource |
| [aws_vpc.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc) | resource |
| [aws_vpc_security_group_egress_rule.alb_all](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.alb_http](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.alb_https](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_ingress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.database_postgres](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_ingress_rule) | resource |
| [azuread_application.aws_credential_audience](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application) | resource |
| [azuread_service_principal.aws_credential_audience](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/service_principal) | resource |
| [azurerm_container_registry.platform](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/container_registry) | resource |
| [azurerm_key_vault.platform](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/key_vault) | resource |
| [azurerm_key_vault_secret.postgres_admin_password](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/key_vault_secret) | resource |
| [azurerm_postgresql_flexible_server.platform](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/postgresql_flexible_server) | resource |
| [azurerm_postgresql_flexible_server_configuration.platform_extensions](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/postgresql_flexible_server_configuration) | resource |
| [azurerm_postgresql_flexible_server_firewall_rule.platform_all](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/postgresql_flexible_server_firewall_rule) | resource |
| [azurerm_resource_group.platform](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group) | resource |
| [azurerm_role_assignment.platform_vault_apply](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_role_assignment.registry_utilities_push](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_service_plan.platform](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/service_plan) | resource |
| [random_password.postgres_admin](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password) | resource |
| [time_sleep.platform_vault_apply](https://registry.terraform.io/providers/hashicorp/time/latest/docs/resources/sleep) | resource |
| [azurerm_client_config.current](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/data-sources/client_config) | data source |
| [azurerm_user_assigned_identity.incubator_tf_apply](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/data-sources/user_assigned_identity) | data source |

## Inputs

No inputs.

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_alb_arn"></a> [alb\_arn](#output\_alb\_arn) | the load balancer arn |
| <a name="output_alb_dns_name"></a> [alb\_dns\_name](#output\_alb\_dns\_name) | the alias target for every project's Route 53 record |
| <a name="output_alb_name"></a> [alb\_name](#output\_alb\_name) | the load balancer name -- looked up today through a data source in modules/dns-entry |
| <a name="output_alb_security_group_id"></a> [alb\_security\_group\_id](#output\_alb\_security\_group\_id) | the load balancer's security group |
| <a name="output_alb_zone_id"></a> [alb\_zone\_id](#output\_alb\_zone\_id) | the load balancer's hosted zone id, needed alongside `alb_dns_name` for an alias |
| <a name="output_azure_aws_credential_audience_client_id"></a> [azure\_aws\_credential\_audience\_client\_id](#output\_azure\_aws\_credential\_audience\_client\_id) | Client ID of the Entra app registration Azure apps request as the audience when exchanging their identity for AWS credentials. |
| <a name="output_azure_container_registry_id"></a> [azure\_container\_registry\_id](#output\_azure\_container\_registry\_id) | ID of the shared container registry, the scope for repository-conditioned role assignments. |
| <a name="output_azure_container_registry_login_server"></a> [azure\_container\_registry\_login\_server](#output\_azure\_container\_registry\_login\_server) | Login server of the shared container registry, e.g. for image references. |
| <a name="output_azure_container_registry_name"></a> [azure\_container\_registry\_name](#output\_azure\_container\_registry\_name) | Name of the shared container registry. |
| <a name="output_azure_key_vault_id"></a> [azure\_key\_vault\_id](#output\_azure\_key\_vault\_id) | ID of the platform Key Vault, which holds the Postgres admin password. |
| <a name="output_azure_postgres_admin_login"></a> [azure\_postgres\_admin\_login](#output\_azure\_postgres\_admin\_login) | Admin login of the shared Azure PostgreSQL server. |
| <a name="output_azure_postgres_admin_password"></a> [azure\_postgres\_admin\_password](#output\_azure\_postgres\_admin\_password) | Admin password of the shared Azure PostgreSQL server, for the root postgresql.azure provider. |
| <a name="output_azure_postgres_fqdn"></a> [azure\_postgres\_fqdn](#output\_azure\_postgres\_fqdn) | Host name of the shared Azure PostgreSQL server. |
| <a name="output_azure_resource_group_name"></a> [azure\_resource\_group\_name](#output\_azure\_resource\_group\_name) | Resource group holding the shared Azure platform. |
| <a name="output_azure_service_plan_id"></a> [azure\_service\_plan\_id](#output\_azure\_service\_plan\_id) | ID of the shared App Service plan every project's Web Apps run on. |
| <a name="output_capacity_provider_name"></a> [capacity\_provider\_name](#output\_capacity\_provider\_name) | the EC2 capacity provider, `incubator-proc-ec2` -- the typo is the real name |
| <a name="output_cluster_arn"></a> [cluster\_arn](#output\_cluster\_arn) | the ECS cluster arn |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | the ECS cluster name -- hardcoded today as `cluster` in modules/container |
| <a name="output_database_security_group_id"></a> [database\_security\_group\_id](#output\_database\_security\_group\_id) | the shared RDS group -- hardcoded today as `vpc_security_group_ids` in database.tf |
| <a name="output_ecs_instance_role_arn"></a> [ecs\_instance\_role\_arn](#output\_ecs\_instance\_role\_arn) | the role the ECS container instances run as |
| <a name="output_ecs_task_execution_role_arn"></a> [ecs\_task\_execution\_role\_arn](#output\_ecs\_task\_execution\_role\_arn) | the role tasks pull images and write logs as -- hardcoded today in modules/container |
| <a name="output_http_listener_arn"></a> [http\_listener\_arn](#output\_http\_listener\_arn) | the HTTP listener, which only redirects to HTTPS |
| <a name="output_https_listener_arn"></a> [https\_listener\_arn](#output\_https\_listener\_arn) | the HTTPS listener -- hardcoded today on every listener rule in modules/container |
| <a name="output_private_subnet_ids"></a> [private\_subnet\_ids](#output\_private\_subnet\_ids) | the two private subnets -- hardcoded today as the ECS service network configuration |
| <a name="output_public_subnet_ids"></a> [public\_subnet\_ids](#output\_public\_subnet\_ids) | the two public subnets, holding the load balancer, NAT gateway and RDS instance |
| <a name="output_vpc_cidr_block"></a> [vpc\_cidr\_block](#output\_vpc\_cidr\_block) | the VPC CIDR -- hardcoded today as the container ingress rule's source |
| <a name="output_vpc_id"></a> [vpc\_id](#output\_vpc\_id) | the platform VPC -- hardcoded today in modules/container twice |
<!-- END_TF_DOCS -->
