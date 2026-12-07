# The shared Azure PostgreSQL server, holding every project database. They were copied
# here from RDS (incubator-prod-database) one project at a time, each in its own cutover,
# and the RDS instance was deleted in hackforla/incubator#324. See hackforla/incubator#311.
#
# Access is deliberately as open as RDS was: public, with a firewall rule for every
# address, so developers can still connect directly. Locking it down is a separate
# discussion after the migration. TLS is required (Azure's default, and RDS enforced it
# with rds.force_ssl = 1, per hackforla/incubator#306).

# ---------------------------------------------------------------------------
# Key Vault for the admin password
# ---------------------------------------------------------------------------

data "azurerm_client_config" "current" {}

# Azure RBAC, not access policies. The plan identity can already read secrets through its
# subscription-wide Key Vault Secrets User role (hackforla/devops-security#238).
resource "azurerm_key_vault" "platform" {
  name                       = "hfla-incubator-platform" # globally unique
  resource_group_name        = azurerm_resource_group.platform.name
  location                   = local.azure_location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  tags                       = local.azure_tags
}

# Lets incubator-tf-apply write the admin password into the vault.
resource "azurerm_role_assignment" "platform_vault_apply" {
  scope                = azurerm_key_vault.platform.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_user_assigned_identity.incubator_tf_apply.principal_id
  principal_type       = "ServicePrincipal"
}

# A fresh role assignment takes a minute or two to take effect, and writing the secret
# before then fails with 403 on the first apply. The trigger makes the wait happen again
# whenever the assignment is recreated (e.g. with the vault), not only the first time.
resource "time_sleep" "platform_vault_apply" {
  create_duration = "120s"
  triggers = {
    role_assignment_id = azurerm_role_assignment.platform_vault_apply.id
  }
}

# ---------------------------------------------------------------------------
# The server
# ---------------------------------------------------------------------------

# Special characters limited to ones that need no escaping in a connection URL: a "#"
# truncates a URL (the Home Unite Us qa URL has two, per hackforla/incubator#306).
resource "random_password" "postgres_admin" {
  length           = 32
  special          = true
  override_special = "-_"
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
}

resource "azurerm_key_vault_secret" "postgres_admin_password" {
  name         = "postgres-admin-password"
  key_vault_id = azurerm_key_vault.platform.id
  value        = random_password.postgres_admin.result
  content_type = "Admin password for ${azurerm_postgresql_flexible_server.platform.name}, login ${azurerm_postgresql_flexible_server.platform.administrator_login}"
  tags         = local.azure_tags

  depends_on = [time_sleep.platform_vault_apply]
}

# Postgres 15 to match RDS (15.17). Burstable B1ms has the same memory as the RDS
# instance and can be resized in place if it struggles.
resource "azurerm_postgresql_flexible_server" "platform" {
  name                          = "hfla-incubator-postgres" # globally unique; becomes <name>.postgres.database.azure.com
  resource_group_name           = azurerm_resource_group.platform.name
  location                      = local.azure_location
  version                       = "15"
  sku_name                      = "B_Standard_B1ms"
  storage_mb                    = 32768
  administrator_login           = "hflaadmin" # "admin" and "postgres" are reserved on Azure
  administrator_password        = random_password.postgres_admin.result
  public_network_access_enabled = true
  tags                          = local.azure_tags

  lifecycle {
    prevent_destroy = true
    # Azure picks an availability zone when none is given; don't plan to move it.
    ignore_changes = [zone]
  }
}

resource "azurerm_postgresql_flexible_server_firewall_rule" "platform_all" {
  name             = "allow-all"
  server_id        = azurerm_postgresql_flexible_server.platform.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "255.255.255.255"
}

# Azure only lets a database CREATE EXTENSION for extensions on this list. These are the
# only ones any project database uses besides plpgsql, all Food Oasis
# (hackforla/incubator#306): postgis, and earthdistance, which needs cube.
resource "azurerm_postgresql_flexible_server_configuration" "platform_extensions" {
  name      = "azure.extensions"
  server_id = azurerm_postgresql_flexible_server.platform.id
  value     = "POSTGIS,CUBE,EARTHDISTANCE"
}
