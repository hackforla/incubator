
module "custom_request_header_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "custom-request-header"
   value = " "

   // Key Vault only since hackforla/incubator#320; the SSM copy was removed after the cutover.
   // The value was copied from SSM by the transfer script.
   aws_enabled   = false
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "gmail_client_id_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "gmail-client-id"
   value = " "

   // Key Vault only since hackforla/incubator#320; the SSM copy was removed after the cutover.
   // The value was copied from SSM by the transfer script.
   aws_enabled   = false
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "gmail_refresh_token_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "gmail-refresh-token"
   value = " "

   // Key Vault only since hackforla/incubator#320; the SSM copy was removed after the cutover.
   // The value was copied from SSM by the transfer script.
   aws_enabled   = false
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "gmail_secret_id_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "gmail-secret-id"
   value = " "

   // Key Vault only since hackforla/incubator#320; the SSM copy was removed after the cutover.
   // The value was copied from SSM by the transfer script.
   aws_enabled   = false
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "mailhog_password_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "mailhog-password"
   value = " "

   // Key Vault only since hackforla/incubator#320; the SSM copy was removed after the cutover.
   // The value was copied from SSM by the transfer script.
   aws_enabled   = false
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "mailhog_user_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "mailhog-user"
   value = " "

   // Key Vault only since hackforla/incubator#320; the SSM copy was removed after the cutover.
   // The value was copied from SSM by the transfer script.
   aws_enabled   = false
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "slack_bot_token_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "slack-bot-token"
   value = " "

   // Key Vault only since hackforla/incubator#320; the SSM copy was removed after the cutover.
   // The value was copied from SSM by the transfer script.
   aws_enabled   = false
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "slack_client_secret_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "slack-client-secret"
   value = " "

   // Key Vault only since hackforla/incubator#320; the SSM copy was removed after the cutover.
   // The value was copied from SSM by the transfer script.
   aws_enabled   = false
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "slack_oauth_token_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "slack-oauth-token"
   value = " "

   // Key Vault only since hackforla/incubator#320; the SSM copy was removed after the cutover.
   // The value was copied from SSM by the transfer script.
   aws_enabled   = false
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "slack_signing_secret_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "slack-signing-secret"
   value = " "

   // Key Vault only since hackforla/incubator#320; the SSM copy was removed after the cutover.
   // The value was copied from SSM by the transfer script.
   aws_enabled   = false
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}