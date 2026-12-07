
module "custom_request_header_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "custom-request-header"
   value = " "

   // Moved from SSM by the transfer script in hackforla/incubator#320.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "gmail_client_id_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "gmail-client-id"
   value = " "

   // Moved from SSM by the transfer script in hackforla/incubator#320.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "gmail_refresh_token_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "gmail-refresh-token"
   value = " "

   // Moved from SSM by the transfer script in hackforla/incubator#320.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "gmail_secret_id_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "gmail-secret-id"
   value = " "

   // Moved from SSM by the transfer script in hackforla/incubator#320.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "mailhog_password_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "mailhog-password"
   value = " "

   // Moved from SSM by the transfer script in hackforla/incubator#320.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "mailhog_user_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "mailhog-user"
   value = " "

   // Moved from SSM by the transfer script in hackforla/incubator#320.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "slack_bot_token_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "slack-bot-token"
   value = " "

   // Moved from SSM by the transfer script in hackforla/incubator#320.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "slack_client_secret_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "slack-client-secret"
   value = " "

   // Moved from SSM by the transfer script in hackforla/incubator#320.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "slack_oauth_token_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "slack-oauth-token"
   value = " "

   // Moved from SSM by the transfer script in hackforla/incubator#320.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "slack_signing_secret_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "slack-signing-secret"
   value = " "

   // Moved from SSM by the transfer script in hackforla/incubator#320.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}