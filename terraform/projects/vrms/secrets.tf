
module "custom_request_header_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "custom-request-header"
   value = " "

   // Also in the Key Vault (hackforla/incubator#320). Created holding the placeholder; the real
   // value is copied from SSM by the transfer script.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "gmail_client_id_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "gmail-client-id"
   value = " "

   // Also in the Key Vault (hackforla/incubator#320). Created holding the placeholder; the real
   // value is copied from SSM by the transfer script.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "gmail_refresh_token_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "gmail-refresh-token"
   value = " "

   // Also in the Key Vault (hackforla/incubator#320). Created holding the placeholder; the real
   // value is copied from SSM by the transfer script.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "gmail_secret_id_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "gmail-secret-id"
   value = " "

   // Also in the Key Vault (hackforla/incubator#320). Created holding the placeholder; the real
   // value is copied from SSM by the transfer script.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "mailhog_password_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "mailhog-password"
   value = " "

   // Also in the Key Vault (hackforla/incubator#320). Created holding the placeholder; the real
   // value is copied from SSM by the transfer script.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "mailhog_user_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "mailhog-user"
   value = " "

   // Also in the Key Vault (hackforla/incubator#320). Created holding the placeholder; the real
   // value is copied from SSM by the transfer script.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "slack_bot_token_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "slack-bot-token"
   value = " "

   // Also in the Key Vault (hackforla/incubator#320). Created holding the placeholder; the real
   // value is copied from SSM by the transfer script.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "slack_client_secret_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "slack-client-secret"
   value = " "

   // Also in the Key Vault (hackforla/incubator#320). Created holding the placeholder; the real
   // value is copied from SSM by the transfer script.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "slack_oauth_token_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "slack-oauth-token"
   value = " "

   // Also in the Key Vault (hackforla/incubator#320). Created holding the placeholder; the real
   // value is copied from SSM by the transfer script.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "slack_signing_secret_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "slack-signing-secret"
   value = " "

   // Also in the Key Vault (hackforla/incubator#320). Created holding the placeholder; the real
   // value is copied from SSM by the transfer script.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}