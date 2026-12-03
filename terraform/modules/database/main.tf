/**
 * # database
 *
 * Creates a database on a shared RDS posgresql instance. The name of the
 * created database has the format `project-name_application-type_environment`.
 * For example, for the production backend database of vrms, the created
 * database name will be `vrms_backend_production`.
 *
 * This module also creates three posgresql users:
 * 1. viewer - read (SELECT) access
 * 1. user - read/write (SELECT, INSERT, UPDATE, DELETE) access
 * 1. owner - admin access (databse owner)
 *
 * The credentials get stored as secrets (SSM parameters). The ARNs of those
 * parameters are output variables, listed below
 *
 * ## Azure
 *
 * With `azure_enabled = true` (and `key_vault_id`, the `azure-project` module's output), the
 * module creates the same database, roles, grants and extensions on the shared Azure server
 * `hfla-incubator-postgres`, and writes the six credentials to the project's Key Vault as well.
 * `aws_enabled` (default true) does the same for RDS and SSM, so a project can run on both
 * clouds during its cutover. Each role gets the **same password on both servers**: the
 * `secret` module generates one value and writes it to both stores, so only the host changes
 * at cutover.
 *
 * The Azure half runs on the root's `postgresql.azure` provider, which has to be passed down
 * explicitly through every module level. A project that calls this module needs:
 *
 * - a `terraform.tf` declaring `configuration_aliases = [postgresql.azure]` for `cyrilgdn/postgresql`;
 * - in the root `main.tf`, on the project's module block,
 *   `providers = { postgresql = postgresql, postgresql.azure = postgresql.azure }`;
 * - the same `providers` map on each call to this module.
 *
 * Other providers are still inherited as usual.
 *
 * ## Tables outside `public`
 *
 * The roles' grants cover the `public` schema only. An application whose tables live in a
 * schema of their own (Civic Tech Index, whose databases were created by the old
 * multi-tenant module, keeps them in a schema named after the database) sets `search_path`
 * and connects as the owner role, which then owns the schema it restores. See
 * hackforla/incubator#316.
 */

// terraform-docs-ignore
data "aws_db_instance" "shared" {
  count = var.aws_enabled ? 1 : 0

  db_instance_identifier = "incubator-prod-database"
}

// terraform-docs-ignore
data "azurerm_postgresql_flexible_server" "shared" {
  count = var.azure_enabled ? 1 : 0

  name                = "hfla-incubator-postgres"
  resource_group_name = "platform"
}

locals {
  name = "${var.project_name}_${var.application_type}_${var.environment}"
}


/*
* Generated Passwords
*/

module "db_owner_password" {
  source = "../secret"
  application_type = var.application_type
  project_name = var.project_name
  environment = var.environment
  length = 48
  name = "db-owner-password"

  aws_enabled   = var.aws_enabled
  azure_enabled = var.azure_enabled
  key_vault_id  = var.key_vault_id
}


module "db_user_password" {
  source = "../secret"
  application_type = var.application_type
  project_name = var.project_name
  environment = var.environment
  length = 48
  name = "db-user-password"

  aws_enabled   = var.aws_enabled
  azure_enabled = var.azure_enabled
  key_vault_id  = var.key_vault_id
}


module "db_viewer_password" {
  source = "../secret"
  application_type = var.application_type
  project_name = var.project_name
  environment = var.environment
  length = 48
  name = "db-viewer-password"

  aws_enabled   = var.aws_enabled
  azure_enabled = var.azure_enabled
  key_vault_id  = var.key_vault_id
}


/*
*  Postgres Roles
*/
resource "postgresql_role" "db_owner" {
  count = var.aws_enabled ? 1 : 0

  name     = "${local.name}_owner"
  login    = true
  password = module.db_owner_password.value

  search_path = var.search_path
}

resource "postgresql_role" "db_user" {
  count = var.aws_enabled ? 1 : 0

  name     = "${local.name}_user"
  login    = true
  password = module.db_user_password.value

  search_path = var.search_path
}

resource "postgresql_role" "db_viewer" {
  count = var.aws_enabled ? 1 : 0

  name     = "${local.name}_viewer"
  login    = true
  password = module.db_viewer_password.value

  search_path = var.search_path
}


/*
* Usernames stored as secrets
*/

module "db_owner_username" {
  source = "../secret"
  application_type = var.application_type
  project_name = var.project_name
  environment = var.environment
  value = "${local.name}_owner"
  name = "db-owner-username"

  aws_enabled   = var.aws_enabled
  azure_enabled = var.azure_enabled
  key_vault_id  = var.key_vault_id
}


module "db_user_username" {
  source = "../secret"
  application_type = var.application_type
  project_name = var.project_name
  environment = var.environment
  value = "${local.name}_user"
  name = "db-user-username"

  aws_enabled   = var.aws_enabled
  azure_enabled = var.azure_enabled
  key_vault_id  = var.key_vault_id
}


module "db_viewer_username" {
  source = "../secret"
  application_type = var.application_type
  project_name = var.project_name
  environment = var.environment
  value = "${local.name}_viewer"
  name = "db-viewer-username"

  aws_enabled   = var.aws_enabled
  azure_enabled = var.azure_enabled
  key_vault_id  = var.key_vault_id
}


/*
*  Postgres Grants - apply permissions to generated roles
*
*  The user grant waits for the viewer grant. Two grants on the same database applied in
*  parallel can fail with "tuple concurrently updated" (hit on Azure for
*  hackforla/incubator#313).
*/

resource "postgresql_grant" "user" {
  count = var.aws_enabled ? 1 : 0

  database    = postgresql_database.db[0].name
  role        = postgresql_role.db_user[0].name
  schema      = "public"
  object_type = "table"
  privileges  = ["SELECT", "INSERT", "UPDATE", "DELETE"]

  depends_on = [postgresql_grant.viewer]
}

resource "postgresql_grant" "viewer" {
  count = var.aws_enabled ? 1 : 0

  database    = postgresql_database.db[0].name
  role        = postgresql_role.db_viewer[0].name
  schema      = "public"
  object_type = "table"
  privileges  = ["SELECT"]
}


/*
* Postgres DB, using generated owner
*/

resource "postgresql_database" "db" {
  count = var.aws_enabled ? 1 : 0

  name  = local.name
  owner = postgresql_role.db_owner[0].name
}


/*
* Postgres extensions
*
* Created by Terraform's provider login rather than by the project's own logins, because
* some extensions (postgis among them) need rds_superuser, which the project logins lack.
*
* create_cascade installs an extension's dependencies with it. Those dependencies are not
* tracked in Terraform state, and should not be listed in var.extensions as well: Terraform
* would then create the same extension twice at once, and the apply can fail. For example,
* earthdistance depends on cube, so a project lists earthdistance and gets both.
*
* drop_cascade is left at its default of false, so removing an extension that objects in
* the database still depend on fails rather than dropping those objects.
*/

resource "postgresql_extension" "this" {
  for_each = var.aws_enabled ? var.extensions : toset([])

  name           = each.value
  database       = postgresql_database.db[0].name
  create_cascade = true
}


/*
* Azure: the same database, roles, grants and extensions on the shared Azure server, through
* the root's postgresql.azure provider. Its login is the server admin, a member of
* azure_pg_admin rather than a superuser.
*
* Extensions must also be on the server's azure.extensions allow-list
* (terraform/platform/azure-database.tf), or CREATE EXTENSION fails. The grants are chained
* for the same reason as the RDS ones above.
*/

resource "postgresql_role" "azure_db_owner" {
  count    = var.azure_enabled ? 1 : 0
  provider = postgresql.azure

  name     = "${local.name}_owner"
  login    = true
  password = module.db_owner_password.value

  search_path = var.search_path
}

resource "postgresql_role" "azure_db_user" {
  count    = var.azure_enabled ? 1 : 0
  provider = postgresql.azure

  name     = "${local.name}_user"
  login    = true
  password = module.db_user_password.value

  search_path = var.search_path
}

resource "postgresql_role" "azure_db_viewer" {
  count    = var.azure_enabled ? 1 : 0
  provider = postgresql.azure

  name     = "${local.name}_viewer"
  login    = true
  password = module.db_viewer_password.value

  search_path = var.search_path
}

resource "postgresql_database" "azure_db" {
  count    = var.azure_enabled ? 1 : 0
  provider = postgresql.azure

  name  = local.name
  owner = postgresql_role.azure_db_owner[0].name
}

resource "postgresql_grant" "azure_user" {
  count    = var.azure_enabled ? 1 : 0
  provider = postgresql.azure

  database    = postgresql_database.azure_db[0].name
  role        = postgresql_role.azure_db_user[0].name
  schema      = "public"
  object_type = "table"
  privileges  = ["SELECT", "INSERT", "UPDATE", "DELETE"]

  depends_on = [postgresql_grant.azure_viewer]
}

# On Azure the public schema in every database is owned by azure_pg_admin, with only USAGE for
# everyone else, so without this the database owner can't create tables. On RDS, as in stock
# PostgreSQL 15, it is owned by pg_database_owner, which includes the database owner.
resource "postgresql_grant" "azure_owner_schema" {
  count    = var.azure_enabled ? 1 : 0
  provider = postgresql.azure

  database    = postgresql_database.azure_db[0].name
  role        = postgresql_role.azure_db_owner[0].name
  schema      = "public"
  object_type = "schema"
  privileges  = ["CREATE", "USAGE"]

  depends_on = [postgresql_grant.azure_user]
}

resource "postgresql_grant" "azure_viewer" {
  count    = var.azure_enabled ? 1 : 0
  provider = postgresql.azure

  database    = postgresql_database.azure_db[0].name
  role        = postgresql_role.azure_db_viewer[0].name
  schema      = "public"
  object_type = "table"
  privileges  = ["SELECT"]
}

resource "postgresql_extension" "azure" {
  for_each = var.azure_enabled ? var.extensions : toset([])
  provider = postgresql.azure

  name           = each.value
  database       = postgresql_database.azure_db[0].name
  create_cascade = true
}
