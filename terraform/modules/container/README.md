<!-- BEGIN_TF_DOCS -->
# container

Runs a container -- a backend, frontend or fullstack application -- as a Linux Web App,
`hfla-<project>-<type>-<env>` (served at `<name>.azurewebsites.net`), on the incubator's shared
App Service plan. Pass the project's `azure-project` module as `azure_project`. The app:

1. Runs in sidecar mode (`linuxFxVersion = SITECONTAINERS`), with the application as its
   main container: `hflaincubator.azurecr.io/<project>/<application_type>:<azure_image_tag>`,
   pulled with the project identity. `azure_image_tag` defaults to the environment name.
   **The image must be in the registry before the app is created**: an app that can't pull
   keeps failing to start, and after about a dozen failures App Service blocks it for a few
   minutes.
2. Gets `container_environment` as app settings, with `azure_container_environment`
   overriding entries by name, and each of `container_environment_secrets` as a Key Vault
   reference built from its `keyVaultSecretId` (the `secret` module's `key_vault_secret_id`
   output). Every container in the app sees every app setting.
3. Uses `health_check_path`, keeps container logs for `azure_log_retention_days`, enforces
   HTTPS and TLS 1.2, and has FTP and basic-auth publishing turned off.
4. Grants Website Contributor on itself to each of `azure_ci_principal_ids` (the
   project's CI identity, from `cicd_integration`), so a deploy workflow can restart it.
   Azure has no built-in role that grants only restart.

Point a hostname at the app with the `dns-entry` module, passing the `azure_web_app` output.

Until hackforla/incubator#323 the module also ran the container on the AWS ECS platform, with
`aws_enabled`/`azure_enabled` inputs that let a project run on both clouds during the Azure
migration (hackforla/incubator#305). That platform is gone, so the ECS half went with it.

## The credential sidecar

`azure_sidecar_enabled` adds the Azure-to-AWS credential sidecar
(`utilities/azure-aws-oidc-sidecar`) and points the app's AWS SDK at it, so the app gets
AWS credentials with no code change. The sidecar assumes this container's **task role**,
`ecs-container-<project>-<type>-<env>` (named for the ECS platform it was created for),
which trusts the Entra OIDC provider, checking the shared audience and the project identity.
Everything the role is allowed to do, including policies callers attach through
`task_role_name`, therefore works from the app. The role exists only with the sidecar.

## Apex domains

Set `azure_apex = true` for an app that serves an apex domain (e.g. `vrms.io`), whose
A record points at the app's inbound IP. The app is then created from a second, identical
resource block that carries `prevent_destroy`, because `prevent_destroy` can't be set from a
variable. Changing `azure_apex` on an existing app moves it between the two blocks, which
needs a one-off `moved` block or the app is destroyed and recreated.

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
| [aws_iam_policy.container_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_policy) | resource |
| [aws_iam_role.instance](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy_attachment.task_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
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
| <a name="input_application_type"></a> [application\_type](#input\_application\_type) | defines what type of application is running, fullstack, frontend, backend, etc. Part of the Web App's and the registry repository's names. | `string` | n/a | yes |
| <a name="input_azure_apex"></a> [azure\_apex](#input\_azure\_apex) | Set for a Web App that serves an apex domain. It is then created with `prevent_destroy`; see "Apex domains" above. | `bool` | `false` | no |
| <a name="input_azure_ci_principal_ids"></a> [azure\_ci\_principal\_ids](#input\_azure\_ci\_principal\_ids) | Principal IDs granted Website Contributor on the Web App, so a deploy workflow can restart it: normally `[module.<project>_cicd.azure_principal_id]`. | `list(string)` | `[]` | no |
| <a name="input_azure_container_environment"></a> [azure\_container\_environment](#input\_azure\_container\_environment) | More environment variables, overriding `container_environment` entries of the same name. Left from the migration, when values differed between the clouds. | <pre>list(object({<br/>    name  = string<br/>    value = string<br/>  }))</pre> | `[]` | no |
| <a name="input_azure_image_tag"></a> [azure\_image\_tag](#input\_azure\_image\_tag) | Tag of `<project>/<application_type>` in the registry for the Web App to run. Defaults to the environment name, which the deploy workflow pushes; set a commit tag to pin one. | `string` | `null` | no |
| <a name="input_azure_log_retention_days"></a> [azure\_log\_retention\_days](#input\_azure\_log\_retention\_days) | Days the Web App keeps container logs. | `number` | `7` | no |
| <a name="input_azure_project"></a> [azure\_project](#input\_azure\_project) | The project's `azure-project` module, passed whole (e.g. `azure_project = module.azure`). | <pre>object({<br/>    resource_group_id     = string<br/>    resource_group_name   = string<br/>    location              = string<br/>    identity_id           = string<br/>    identity_client_id    = string<br/>    identity_principal_id = string<br/>  })</pre> | n/a | yes |
| <a name="input_azure_sidecar_enabled"></a> [azure\_sidecar\_enabled](#input\_azure\_sidecar\_enabled) | Run the Azure-to-AWS credential sidecar beside the app, so the app's AWS SDK gets credentials for this container's task role. | `bool` | `false` | no |
| <a name="input_azure_sidecar_image_tag"></a> [azure\_sidecar\_image\_tag](#input\_azure\_sidecar\_image\_tag) | Tag of `utilities/azure-aws-oidc-sidecar` in the registry: a commit SHA, since the sidecar has no `latest` tag. | `string` | `"fd8d0e1"` | no |
| <a name="input_container_environment"></a> [container\_environment](#input\_container\_environment) | a list of name/value pairs of environmental variables. example: `{name = 'environment', value = 'production'}` | <pre>list(object({<br/>    name  = string<br/>    value = string<br/>  }))</pre> | n/a | yes |
| <a name="input_container_environment_secrets"></a> [container\_environment\_secrets](#input\_container\_environment\_secrets) | Like `container_environment`, but each value is a Key Vault reference. Database credentials and such should use this. Example: `{name = 'postgresql_password', keyVaultSecretId = (KEY VAULT SECRET ID)}`, where the id is the `secret` module's `key_vault_secret_id` output. | <pre>list(object({<br/>    name             = string<br/>    keyVaultSecretId = string<br/>  }))</pre> | `[]` | no |
| <a name="input_container_port"></a> [container\_port](#input\_container\_port) | The port the application listens on inside the container. | `number` | n/a | yes |
| <a name="input_environment"></a> [environment](#input\_environment) | n/a | `string` | n/a | yes |
| <a name="input_health_check_path"></a> [health\_check\_path](#input\_health\_check\_path) | Path App Service's health check requests. It should return HTTP 200 while the app is up. | `string` | `"/"` | no |
| <a name="input_project_name"></a> [project\_name](#input\_project\_name) | HfLA project name (vrms, home-unite-us, civic-tech-index, etc). This is what the `project` tag carries, so it must be the project name from the tag standard -- never an application, environment or repository name. | `any` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_azure_default_hostname"></a> [azure\_default\_hostname](#output\_azure\_default\_hostname) | The Web App's `<name>.azurewebsites.net` hostname, which works before any custom hostname is bound. |
| <a name="output_azure_web_app"></a> [azure\_web\_app](#output\_azure\_web\_app) | The Web App, for the `dns-entry` module's `azure_web_app` input. |
| <a name="output_azure_web_app_id"></a> [azure\_web\_app\_id](#output\_azure\_web\_app\_id) | Resource ID of the Azure Web App. |
| <a name="output_azure_web_app_name"></a> [azure\_web\_app\_name](#output\_azure\_web\_app\_name) | Name of the Azure Web App. |
| <a name="output_task_role_arn"></a> [task\_role\_arn](#output\_task\_role\_arn) | ARN of the task role the credential sidecar assumes: the role application code's AWS calls run as, and the place project-specific AWS permissions go. Null without `azure_sidecar_enabled`. See [Container Permissions](https://github.com/hackforla/incubator/wiki/Container-Permissions) on the incubator wiki for what it already grants and how to add to it. |
| <a name="output_task_role_name"></a> [task\_role\_name](#output\_task\_role\_name) | IAM role name of the task role. Null without `azure_sidecar_enabled`. |
<!-- END_TF_DOCS -->