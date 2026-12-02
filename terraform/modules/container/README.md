<!-- BEGIN_TF_DOCS -->
# container

This module sets up a running container within ECS. This could be a backend, frontend,
or fullstack container

Some things to watch out for:
1. `listener_priority` - determines the order that load balancer rules run in when
forwarding traffic to the service. If you have a backend that runs with the path `/api/v1`,
and a frontend that just runs with `/`, make sure that the backend has a lower listener
priority than the frontend, otherwise all traffic will be sent to the frontend.

## Azure

`aws_enabled` (default `true`) and `azure_enabled` (default `false`) choose where the
container runs, so a project can run on both clouds while it migrates and drop AWS
afterwards. **Turning `aws_enabled` off destroys the ECS service**, its task definition,
target group, listener rule, log group and execution role.

With `azure_enabled`, the container also runs as a Linux Web App, `hfla-<project>-<type>-<env>`
(served at `<name>.azurewebsites.net`), on the shared App Service plan. Pass the project's
`azure-project` module as `azure_project`. The app:

1. Runs in sidecar mode (`linuxFxVersion = SITECONTAINERS`), with the application as its
   main container: `hflaincubator.azurecr.io/<project>/<application_type>:<azure_image_tag>`,
   pulled with the project identity. `azure_image_tag` defaults to the environment name.
   **The image must be in the registry before `azure_enabled` is set**: an app that
   can't pull keeps failing to start, and after about a dozen failures App Service blocks
   it for a few minutes.
2. Gets `container_environment` as app settings, with `azure_container_environment`
   overriding entries by name (e.g. a database host that differs between the clouds), and
   each of `container_environment_secrets` as a Key Vault reference built from its
   `keyVaultSecretId` (the `secret` module's `key_vault_secret_id` output). Every container
   in the app sees every app setting.
3. Uses `health_check_path`, keeps container logs for `azure_log_retention_days`, enforces
   HTTPS and TLS 1.2, and has FTP and basic-auth publishing turned off.
4. Grants Website Contributor on itself to each of `azure_ci_principal_ids` (the
   project's CI identity, from `cicd_integration`), so a deploy workflow can restart it.
   Azure has no built-in role that grants only restart.

### The credential sidecar

`azure_sidecar_enabled` adds the Azure-to-AWS credential sidecar
(`utilities/azure-aws-oidc-sidecar`) and points the app's AWS SDK at it, so the app gets
AWS credentials with no code change. The sidecar assumes this container's **task role**,
the same role ECS uses: the role gains a second trust statement for the Entra OIDC
provider, checking the shared audience and the project identity. Everything the role is
allowed to do, including policies callers attach through `task_role_name`, therefore
works on Azure too. The task role exists while either ECS or the sidecar needs it.

### Apex domains

Set `azure_apex = true` for an app that serves an apex domain (e.g. `vrms.io`), whose
A record points at the app's inbound IP. The app is then created from a second, identical
resource block that carries `prevent_destroy`, because `prevent_destroy` can't be set from a
variable. Changing `azure_apex` on an existing app moves it between the two blocks, which
needs a one-off `moved` block or the app is destroyed and recreated.

## Network modes

`network_mode` is `awsvpc` by default. Each task then gets its own ENI, its own private
IP and its own security group, and the target group registers that IP. ENI slots per
instance are limited and ECS cannot binpack on them, which is what caps how many tasks a
host can hold. Fargate supports only `awsvpc`.

`bridge` puts the task on Docker's bridge network on the host instead, and changes four
things:

1. No ENI. The task shares the host's interface, so it does not use an ENI slot.
2. A random host port. `hostPort` is `0`, so Docker picks a free one. A fixed host port
   would collide, because several services listen on the same container port.
3. `instance` targets. The target group registers the host and that random port, and
   health checks follow it on `traffic-port`.
4. No security group of its own. The module creates none, and the task sits behind the
   host's security group, the VPC default group, which allows all inbound traffic. The
   hosts are in private subnets, so that is not reachable from the internet.

Containers on the bridge network cannot reach the host's instance credentials only
because the hosts set an instance metadata hop limit of 1 (hackforla/incubator#251).

Switching a service changes `target_type`, which is part of `local.tg_suffix`, so it gets
a new target group stood up beside the old one.

## How the target group name is built

An ELB target group name cannot exceed 32 characters. That limit is verified against
live AWS rather than assumed: `describe-target-groups` accepts a 32-character name and
returns `TargetGroupNotFound`, and rejects a 33-character one with
`ValidationError: Target group name ... cannot be longer than '32' characters`.

`name_prefix` on `aws_lb_target_group` is not an alternative -- the provider rejects it
above 6 characters, which is far too short to carry a project, an application type and
an environment.

So the module derives the name itself, from a ladder of candidates. The first one that
fits in 32 characters wins:

1. `<project>-<application_type>-<environment>-<hash>` -- the full, readable name. Every
   target group in the account uses this today except civic-tech-index's and
   civic-tech-jobs', which fall to rung 2.
2. `<initials>-<abbr>-<environment>-<hash>` -- the project reduced to the initials of its
   hyphen-separated words and the application type to two letters. These are abbreviated
   *together*, rather than trying the application type alone first, so that a name which
   overflows drops to something obviously abbreviated instead of a near-miss that still
   reads like the full name.
3. `<initials, 14 max>-<md5 of the full name, 8>-<hash>` -- at most 27 characters, so it
   always fits. This exists for a single-word project name too long for rung 2, and is
   unreachable in practice. Do not drop it because no current project reaches it: without
   it, such a name fails at apply with an AWS `ValidationError` instead of producing a
   legal, deterministic name.

Rung 3 carries two independent hashes, which looks redundant and is not. They hash
different things for different reasons: `md5` of the full name distinguishes two projects
whose initials collide, and `local.tg_suffix` changes whenever an attribute forces the
target group to be replaced.

Rungs 1 and 2 have no such collision resistance -- two projects whose initials, abbreviated
application type and environment all coincide would produce the same rung-2 name, and the
ladder does not detect that. No current pair collides. If one ever does, AWS refuses the
duplicate at apply time.

Only the target group name is abbreviated. `local.envappname` still spells the application
type out in full, because it names the ECS service, task-definition family, log group,
security group and IAM role, none of which is length-constrained.

## Giving a project an S3 bucket its container can reach

The task role already allows `s3:ListBucket`, `s3:GetObject`, `s3:PutObject` and
`s3:DeleteObject` on any bucket tagged with this project's name, so a new bucket needs no
change to this module and no change to the policy. It needs three things of its own, in
the project's own directory:

1. `aws_s3_bucket` -- the bucket itself.
2. `tags = { project = local.project_name }` on it. The value is the HfLA project name,
   never an application or repository name; see the `project` tag standard in
   DR-Machine-to-machine-IAM-scoping.
3. `aws_s3_bucket_abac` with `status = "Enabled"`. **Without this the bucket is
   unreachable**, because S3 does not evaluate tag conditions against a bucket that has
   not opted in to attribute-based access control. The failure is silent: the policy
   looks correct and the container gets AccessDenied.

Enabling ABAC also changes how that bucket's tags are managed -- `PutBucketTagging` and
`DeleteBucketTagging` stop working in favour of `TagResource` and `UntagResource`. The
provider handles this on its own, using the S3 Control tagging APIs when the caller holds
`s3:TagResource`, `s3:UntagResource` and `s3:ListTagsForResource`. `incubator-tf-apply`
and `incubator-tf-plan` both do, so there is nothing to grant; a future CI role scoped
more tightly than either would need those three actions added.

A bucket belonging to no single project -- the Terraform state buckets, the CloudTrail log
buckets -- correctly carries no `project` tag and wants no ABAC opt-in. Leaving ABAC
disabled is what keeps it out of reach of every task role.

## Cognito

The task role allows `AdminGetUser`, `AdminCreateUser`, `AdminAddUserToGroup` and
`AdminDeleteUser` on any user pool tagged with this project's name. Cognito needs no
per-resource opt-in, so tagging the pool is the whole of it.

Those four are the only Cognito operations that need IAM at all. An application's other
calls -- `SignUp`, `ConfirmSignUp`, `ResendConfirmationCode`, `InitiateAuth`,
`RespondToAuthChallenge`, `GetUser`, `GlobalSignOut`, `ForgotPassword`,
`ConfirmForgotPassword` -- are unauthenticated APIs that authorize against the end user's
own credentials. They work with no role permissions and cannot be restricted by adding
any, so an application failing on one of those has a different problem.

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
| [aws_cloudwatch_log_group.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_group) | resource |
| [aws_ecs_service.fargate](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ecs_service) | resource |
| [aws_ecs_task_definition.task](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ecs_task_definition) | resource |
| [aws_iam_policy.container_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_policy) | resource |
| [aws_iam_policy.execution_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_policy) | resource |
| [aws_iam_role.execution](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.instance](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy_attachment.execution_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.task_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_lb_listener_rule.static](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lb_listener_rule) | resource |
| [aws_lb_target_group.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lb_target_group) | resource |
| [aws_security_group.container](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_vpc_security_group_egress_rule.allow_all_traffic](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_egress_rule) | resource |
| [aws_vpc_security_group_ingress_rule.container_ingress_port](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc_security_group_ingress_rule) | resource |
| [azapi_resource.main_container](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.sidecar_container](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.web_app](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.web_app_apex](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_update_resource.basic_auth_off](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/update_resource) | resource |
| [azapi_update_resource.logs](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/update_resource) | resource |
| [azurerm_role_assignment.web_app_ci](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_additional_host_urls"></a> [additional\_host\_urls](#input\_additional\_host\_urls) | if multiple hostnames route to this container. For example, both `www.vrms.io` and `vrms.io` | `list(string)` | `[]` | no |
| <a name="input_application_type"></a> [application\_type](#input\_application\_type) | defines what type of application is running, fullstack, client, backend, etc. will be used for cloudwatch logs | `string` | n/a | yes |
| <a name="input_aws_enabled"></a> [aws\_enabled](#input\_aws\_enabled) | Run the container on ECS. Turning it off destroys the ECS service, task definition, target group, listener rule, log group and execution role. | `bool` | `true` | no |
| <a name="input_azure_apex"></a> [azure\_apex](#input\_azure\_apex) | Set for a Web App that serves an apex domain. It is then created with `prevent_destroy`; see "Apex domains" above. | `bool` | `false` | no |
| <a name="input_azure_ci_principal_ids"></a> [azure\_ci\_principal\_ids](#input\_azure\_ci\_principal\_ids) | Principal IDs granted Website Contributor on the Web App, so a deploy workflow can restart it: normally `[module.<project>_cicd.azure_principal_id]`. | `list(string)` | `[]` | no |
| <a name="input_azure_container_environment"></a> [azure\_container\_environment](#input\_azure\_container\_environment) | Environment variables for the Web App only, overriding `container_environment` entries of the same name. For values that differ between the clouds, such as a database host. | <pre>list(object({<br/>    name  = string<br/>    value = string<br/>  }))</pre> | `[]` | no |
| <a name="input_azure_enabled"></a> [azure\_enabled](#input\_azure\_enabled) | Run the container as an Azure Web App. Needs `azure_project`, and the image already in the registry. | `bool` | `false` | no |
| <a name="input_azure_image_tag"></a> [azure\_image\_tag](#input\_azure\_image\_tag) | Tag of `<project>/<application_type>` in the registry for the Web App to run. Defaults to the environment name, which the deploy workflow pushes; set a commit tag to pin one. | `string` | `null` | no |
| <a name="input_azure_log_retention_days"></a> [azure\_log\_retention\_days](#input\_azure\_log\_retention\_days) | Days the Web App keeps container logs. | `number` | `7` | no |
| <a name="input_azure_project"></a> [azure\_project](#input\_azure\_project) | The project's `azure-project` module, passed whole (e.g. `azure_project = module.azure_project`). Only used with `azure_enabled`. | <pre>object({<br/>    resource_group_id     = string<br/>    resource_group_name   = string<br/>    location              = string<br/>    identity_id           = string<br/>    identity_client_id    = string<br/>    identity_principal_id = string<br/>  })</pre> | `null` | no |
| <a name="input_azure_sidecar_enabled"></a> [azure\_sidecar\_enabled](#input\_azure\_sidecar\_enabled) | Run the Azure-to-AWS credential sidecar beside the app, so the app's AWS SDK gets credentials for this container's task role. | `bool` | `false` | no |
| <a name="input_azure_sidecar_image_tag"></a> [azure\_sidecar\_image\_tag](#input\_azure\_sidecar\_image\_tag) | Tag of `utilities/azure-aws-oidc-sidecar` in the registry: a commit SHA, since the sidecar has no `latest` tag. | `string` | `"fd8d0e1"` | no |
| <a name="input_container_cpu"></a> [container\_cpu](#input\_container\_cpu) | CPU allocation for the container. 1024 is a full vCPU. Typically containers can run on much less | `number` | `256` | no |
| <a name="input_container_environment"></a> [container\_environment](#input\_container\_environment) | a list of name/value pairs of environmental variables. example: `{name = 'environment', value = 'production'}` | <pre>list(object({<br/>    name = string<br/>    value = string<br/>  }))</pre> | n/a | yes |
| <a name="input_container_environment_secrets"></a> [container\_environment\_secrets](#input\_container\_environment\_secrets) | similar to `container_environment`, but values are set from secrets. Database credentails and such should use this. example: `{name = 'postgresql_password', valueFrom = (SECRET_ARN), keyVaultSecretId = (KEY VAULT SECRET ID)}`. With the `secret` module, `valueFrom` is its `arn` output (needed when `aws_enabled`) and `keyVaultSecretId` its `key_vault_secret_id` output (needed when `azure_enabled`). | <pre>list(object({<br/>    name             = string<br/>    valueFrom        = optional(string)<br/>    keyVaultSecretId = optional(string)<br/>  }))</pre> | `[]` | no |
| <a name="input_container_image"></a> [container\_image](#input\_container\_image) | The full address of the ECR image used by the container: for example `035866691871.dkr.ecr.us-west-2.amazonaws.com/civic-tech-index-backend:77845e0`. Required when `aws_enabled`; the Azure image is set by `azure_image_tag`. | `string` | `null` | no |
| <a name="input_container_memory"></a> [container\_memory](#input\_container\_memory) | memory allocation in MB. 1024 is one full gig of memory | `number` | `1024` | no |
| <a name="input_container_memory_reservation"></a> [container\_memory\_reservation](#input\_container\_memory\_reservation) | Soft memory limit in MiB. ECS subtracts this from a container instance when placing the task; the container may burst above it up to `container_memory`, which stays the hard cap. EC2 launch type only. | `number` | `256` | no |
| <a name="input_container_port"></a> [container\_port](#input\_container\_port) | what port this container opens up to the outside | `number` | n/a | yes |
| <a name="input_deployment_maximum_percent"></a> [deployment\_maximum\_percent](#input\_deployment\_maximum\_percent) | Ceiling on running tasks during a deploy. Defaults to 200, which lets a deploy start the new task before stopping the old one. | `number` | `null` | no |
| <a name="input_deployment_minimum_healthy_percent"></a> [deployment\_minimum\_healthy\_percent](#input\_deployment\_minimum\_healthy\_percent) | Percent of the desired count that must stay running during a deploy. Leave null to derive from `environment`: 100 for prod, 0 everywhere else. | `number` | `null` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | n/a | `string` | n/a | yes |
| <a name="input_health_check_matcher"></a> [health\_check\_matcher](#input\_health\_check\_matcher) | HTTP codes the load balancer health check accepts as healthy, comma-separated or as a range, for example `200-299` | `string` | `"200,400,404"` | no |
| <a name="input_health_check_path"></a> [health\_check\_path](#input\_health\_check\_path) | path for load balancer health checks. This path should return HTTP 200 if the app is up. This path does not need to follow the prefix of `path`, it can be any path | `string` | `"/"` | no |
| <a name="input_hostname"></a> [hostname](#input\_hostname) | hostname for load balancer routing, ex: "www.vrms.io". Required when `aws_enabled`. | `string` | `null` | no |
| <a name="input_launch_type"></a> [launch\_type](#input\_launch\_type) | infrastructure type, either `ec2` or `fargate`. Always use `ec2` unless you have a good reason | `string` | `"fargate"` | no |
| <a name="input_listener_priority"></a> [listener\_priority](#input\_listener\_priority) | rule priority for load balancer rules. Make sure that rules with a longer path, `/api/v1/*` have a LOWER priority (evaluated first) than shorter ones, `/*`. Required when `aws_enabled`. | `number` | `null` | no |
| <a name="input_network_mode"></a> [network\_mode](#input\_network\_mode) | Task networking, either `awsvpc` (the default) or `bridge`. `bridge` shares the host's interface and uses no ENI, which is how many services fit on one small instance; see "Network modes" at the top of this page. Fargate supports only `awsvpc`. | `string` | `"awsvpc"` | no |
| <a name="input_path"></a> [path](#input\_path) | path for load balancer routing, for example `/api/*` | `string` | `null` | no |
| <a name="input_project_name"></a> [project\_name](#input\_project\_name) | HfLA project name (vrms, home-unite-us, civic-tech-index, etc). This is what the `project` tag carries, so it must be the project name from the tag standard -- never an application, environment or repository name. | `any` | n/a | yes |
| <a name="input_use_own_execution_role"></a> [use\_own\_execution\_role](#input\_use\_own\_execution\_role) | `true` (the default) runs the task under this container's own project-scoped execution role. `false` falls back to the shared `incubator-prod-ecs-task-role`, which is to be deleted once nothing uses it; this variable goes with it. See hackforla/incubator#201. | `bool` | `true` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_azure_default_hostname"></a> [azure\_default\_hostname](#output\_azure\_default\_hostname) | The Web App's `<name>.azurewebsites.net` hostname, which works before any custom hostname is bound. Null when `azure_enabled` is false. |
| <a name="output_azure_web_app"></a> [azure\_web\_app](#output\_azure\_web\_app) | The Web App, for the `dns-entry` module's `azure_web_app` input. Null when `azure_enabled` is false. |
| <a name="output_azure_web_app_id"></a> [azure\_web\_app\_id](#output\_azure\_web\_app\_id) | Resource ID of the Azure Web App. Null when `azure_enabled` is false. |
| <a name="output_azure_web_app_name"></a> [azure\_web\_app\_name](#output\_azure\_web\_app\_name) | Name of the Azure Web App. Null when `azure_enabled` is false. |
| <a name="output_execution_role_arn"></a> [execution\_role\_arn](#output\_execution\_role\_arn) | ARN of the execution role generated for this container. It pulls the image, writes logs and reads secrets, scoped to this container's project. |
| <a name="output_execution_role_name"></a> [execution\_role\_name](#output\_execution\_role\_name) | IAM role name of the execution role generated for this container. |
| <a name="output_task_role_arn"></a> [task\_role\_arn](#output\_task\_role\_arn) | ARN of the task role that this container uses. This is the role application code runs as, and the place project-specific AWS permissions go. See [Container Permissions](https://github.com/hackforla/incubator/wiki/Container-Permissions) on the incubator wiki for what it already grants and how to add to it. |
| <a name="output_task_role_name"></a> [task\_role\_name](#output\_task\_role\_name) | IAM role name of the task role that this container uses. |
<!-- END_TF_DOCS -->