<!-- BEGIN_TF_DOCS -->
# database

Creates a database on a shared RDS posgresql instance. The name of the
created database has the format `project-name_application-type_environment`.
For example, for the production backend database of vrms, the created
database name will be `vrms_backend_production`.

This module also creates three posgresql users:
1. viewer - read (SELECT) access
1. user - read/write (SELECT, INSERT, UPDATE, DELETE) access
1. owner - admin access (databse owner)

The credentials get stored as secrets (SSM parameters). The ARNs of those
parameters are output variables, listed below

## Azure

With `azure_enabled = true` (and `key_vault_id`, the `azure-project` module's output), the
module creates the same database, roles, grants and extensions on the shared Azure server
`hfla-incubator-postgres`, and writes the six credentials to the project's Key Vault as well.
`aws_enabled` (default true) does the same for RDS and SSM, so a project can run on both
clouds during its cutover. Each role gets the **same password on both servers**: the
`secret` module generates one value and writes it to both stores, so only the host changes
at cutover.

The Azure half runs on the root's `postgresql.azure` provider, which has to be passed down
explicitly through every module level. A project that calls this module needs:

- a `terraform.tf` declaring `configuration_aliases = [postgresql.azure]` for `cyrilgdn/postgresql`;
- in the root `main.tf`, on the project's module block,
  `providers = { postgresql = postgresql, postgresql.azure = postgresql.azure }`;
- the same `providers` map on each call to this module.

Other providers are still inherited as usual.

## Tables outside `public`

The roles' grants cover the `public` schema only. An application whose tables live in a
schema of their own (Civic Tech Index, whose databases were created by the old
multi-tenant module, keeps them in a schema named after the database) sets `search_path`
and connects as the owner role, which then owns the schema it restores. See
hackforla/incubator#316.

## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_postgresql"></a> [postgresql](#requirement\_postgresql) | 1.25.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_postgresql"></a> [postgresql](#provider\_postgresql) | 1.25.0 |
| <a name="provider_postgresql.azure"></a> [postgresql.azure](#provider\_postgresql.azure) | 1.25.0 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_db_owner_password"></a> [db\_owner\_password](#module\_db\_owner\_password) | ../secret | n/a |
| <a name="module_db_owner_username"></a> [db\_owner\_username](#module\_db\_owner\_username) | ../secret | n/a |
| <a name="module_db_user_password"></a> [db\_user\_password](#module\_db\_user\_password) | ../secret | n/a |
| <a name="module_db_user_username"></a> [db\_user\_username](#module\_db\_user\_username) | ../secret | n/a |
| <a name="module_db_viewer_password"></a> [db\_viewer\_password](#module\_db\_viewer\_password) | ../secret | n/a |
| <a name="module_db_viewer_username"></a> [db\_viewer\_username](#module\_db\_viewer\_username) | ../secret | n/a |

## Resources

| Name | Type |
|------|------|
| [postgresql_database.azure_db](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/database) | resource |
| [postgresql_database.db](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/database) | resource |
| [postgresql_extension.azure](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/extension) | resource |
| [postgresql_extension.this](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/extension) | resource |
| [postgresql_grant.azure_owner_schema](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/grant) | resource |
| [postgresql_grant.azure_user](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/grant) | resource |
| [postgresql_grant.azure_viewer](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/grant) | resource |
| [postgresql_grant.user](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/grant) | resource |
| [postgresql_grant.viewer](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/grant) | resource |
| [postgresql_role.azure_db_owner](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/role) | resource |
| [postgresql_role.azure_db_user](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/role) | resource |
| [postgresql_role.azure_db_viewer](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/role) | resource |
| [postgresql_role.db_owner](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/role) | resource |
| [postgresql_role.db_user](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/role) | resource |
| [postgresql_role.db_viewer](https://registry.terraform.io/providers/cyrilgdn/postgresql/1.25.0/docs/resources/role) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_application_type"></a> [application\_type](#input\_application\_type) | frontend, backend, or fullstack | `string` | n/a | yes |
| <a name="input_aws_enabled"></a> [aws\_enabled](#input\_aws\_enabled) | Create the database and roles on the shared RDS instance, and store the credentials in SSM. | `bool` | `true` | no |
| <a name="input_azure_enabled"></a> [azure\_enabled](#input\_azure\_enabled) | Create the database and roles on the shared Azure server, and store the credentials in the project's Key Vault. Needs `key_vault_id`, and the `postgresql.azure` provider passed in (see above). | `bool` | `false` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | what environment this is for - staging, production, etc | `string` | n/a | yes |
| <a name="input_extensions"></a> [extensions](#input\_extensions) | PostgreSQL extensions to create in the database, for example `["postgis"]`. Extensions they depend on are installed with them by CASCADE, so list only the ones the application uses. | `set(string)` | `[]` | no |
| <a name="input_key_vault_id"></a> [key\_vault\_id](#input\_key\_vault\_id) | ID of the project's Key Vault, the `key_vault_id` output of the `azure-project` module. Only used with `azure_enabled`. | `string` | `null` | no |
| <a name="input_project_name"></a> [project\_name](#input\_project\_name) | HfLA project name (vrms, home-unite-us, etc) | `string` | n/a | yes |
| <a name="input_search_path"></a> [search\_path](#input\_search\_path) | Schemas set as the `search_path` of all three roles, for an application whose tables are not in `public`, for example `["cti_stage"]`. Left unset, the roles keep PostgreSQL's default. | `list(string)` | `null` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_azure_host"></a> [azure\_host](#output\_azure\_host) | Hostname of the shared Azure PostgreSQL server. Null when `azure_enabled` is false. |
| <a name="output_database"></a> [database](#output\_database) | name of created postgresql database, the same on RDS and Azure |
| <a name="output_host"></a> [host](#output\_host) | hostname URL of RDS postgresql database. Null when `aws_enabled` is false. |
| <a name="output_owner_password"></a> [owner\_password](#output\_owner\_password) | 'owner' user password credential |
| <a name="output_owner_password_arn"></a> [owner\_password\_arn](#output\_owner\_password\_arn) | SSM parameter ARN of password for 'owner' user. Null when `aws_enabled` is false. |
| <a name="output_owner_password_key_vault_secret_id"></a> [owner\_password\_key\_vault\_secret\_id](#output\_owner\_password\_key\_vault\_secret\_id) | Versionless Key Vault secret ID of the password for 'owner' user, for the `container` module's `keyVaultSecretId`. Null when `azure_enabled` is false. |
| <a name="output_owner_username"></a> [owner\_username](#output\_owner\_username) | login username of 'owner' user |
| <a name="output_owner_username_key_vault_secret_id"></a> [owner\_username\_key\_vault\_secret\_id](#output\_owner\_username\_key\_vault\_secret\_id) | Versionless Key Vault secret ID of the username of 'owner' user, for the `container` module's `keyVaultSecretId`. Null when `azure_enabled` is false. |
| <a name="output_port"></a> [port](#output\_port) | running port of the postgresql database, the same on RDS and Azure |
| <a name="output_user_password"></a> [user\_password](#output\_user\_password) | 'user' user password credential |
| <a name="output_user_password_arn"></a> [user\_password\_arn](#output\_user\_password\_arn) | SSM parameter ARN of password for 'user' user. Null when `aws_enabled` is false. |
| <a name="output_user_password_key_vault_secret_id"></a> [user\_password\_key\_vault\_secret\_id](#output\_user\_password\_key\_vault\_secret\_id) | Versionless Key Vault secret ID of the password for 'user' user, for the `container` module's `keyVaultSecretId`. Null when `azure_enabled` is false. |
| <a name="output_user_username"></a> [user\_username](#output\_user\_username) | login username of 'user' user |
| <a name="output_user_username_key_vault_secret_id"></a> [user\_username\_key\_vault\_secret\_id](#output\_user\_username\_key\_vault\_secret\_id) | Versionless Key Vault secret ID of the username of 'user' user, for the `container` module's `keyVaultSecretId`. Null when `azure_enabled` is false. |
| <a name="output_viewer_password"></a> [viewer\_password](#output\_viewer\_password) | 'viewer' user password credential |
| <a name="output_viewer_password_arn"></a> [viewer\_password\_arn](#output\_viewer\_password\_arn) | SSM parameter ARN of password for 'viewer' user. Null when `aws_enabled` is false. |
| <a name="output_viewer_password_key_vault_secret_id"></a> [viewer\_password\_key\_vault\_secret\_id](#output\_viewer\_password\_key\_vault\_secret\_id) | Versionless Key Vault secret ID of the password for 'viewer' user, for the `container` module's `keyVaultSecretId`. Null when `azure_enabled` is false. |
| <a name="output_viewer_username"></a> [viewer\_username](#output\_viewer\_username) | login username of 'viewer' user |
| <a name="output_viewer_username_key_vault_secret_id"></a> [viewer\_username\_key\_vault\_secret\_id](#output\_viewer\_username\_key\_vault\_secret\_id) | Versionless Key Vault secret ID of the username of 'viewer' user, for the `container` module's `keyVaultSecretId`. Null when `azure_enabled` is false. |
<!-- END_TF_DOCS -->    