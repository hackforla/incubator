module "dev_dns_entry" {
   source = "../../modules/dns-entry"
   subdomain = "dev"
   zone_id = aws_route53_zone.this.zone_id

   // Azure (hackforla/incubator#320): binds dev.vrms.io to the router, which splits /api/ to
   // the backend and everything else to the frontend. target = "azure" is the cutover.
   azure_enabled = true
   azure_web_app = module.dev_router.azure_web_app
   target        = "aws"
}

// The dev router: App Service can't route by path, so dev.vrms.io is bound to this nginx app,
// which forwards /api/ to the backend and the rest to the frontend, as the load balancer's
// listener rules 400 and 401 do on AWS. See modules/azure-router.
module "dev_router" {
   source       = "../../modules/azure-router"
   project_name = local.project_name
   environment  = "dev"
   azure_project = module.azure
   image_tag    = "15620a1" // utilities/nginx-router, pushed by build-nginx-router.yml
   routes = [
      { path = "/api/", upstream_host = module.backend_dev_service.azure_default_hostname },
      { path = "/", upstream_host = module.frontend_dev_service.azure_default_hostname },
   ]
}

module "dev_database_url_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "dev-database-url"
   value = " "

   // Also in the Key Vault (hackforla/incubator#320). Created holding the placeholder; the real
   // value is copied from SSM by the transfer script.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}


module "backend_dev_service" {
   source = "../../modules/container"
   project_name = local.project_name
   environment = "dev"
   application_type = "backend"
   
   launch_type = "ec2"
   network_mode = "bridge"
   
   container_port = 4000
   container_image = "${module.ecr_backend.repository_url}:dev"
   container_environment = [
      { "name": "BACKEND_PORT", "value": "4000"},
      { "name": "GMAIL_EMAIL", "value": "vrms.signup@gmail.com"},
      { "name": "MAILHOG_PORT", "value": "1025"},
      { "name": "REACT_APP_PROXY", "value": "http://localhost:4000"},
      { "name": "SLACK_CHANNEL_ID", "value": "D018H4TM94P"},
      { "name": "SLACK_CLIENT_ID", "value": "1302534787829.1327799404688"},
      { "name": "SLACK_TEAM_ID", "value": "T018WFQP5QD"}
   ]
   container_environment_secrets = [
      { "name": "CUSTOM_REQUEST_HEADER", "valueFrom": module.custom_request_header_secret.arn, "keyVaultSecretId": module.custom_request_header_secret.key_vault_secret_id},
      { "name": "DATABASE_URL", "valueFrom": module.dev_database_url_secret.arn, "keyVaultSecretId": module.dev_database_url_secret.key_vault_secret_id},
      { "name": "GMAIL_CLIENT_ID", "valueFrom": module.gmail_client_id_secret.arn, "keyVaultSecretId": module.gmail_client_id_secret.key_vault_secret_id},
      { "name": "GMAIL_REFRESH_TOKEN", "valueFrom": module.gmail_refresh_token_secret.arn, "keyVaultSecretId": module.gmail_refresh_token_secret.key_vault_secret_id},
      { "name": "GMAIL_SECRET_ID", "valueFrom": module.gmail_secret_id_secret.arn, "keyVaultSecretId": module.gmail_secret_id_secret.key_vault_secret_id},
      { "name": "MAILHOG_PASSWORD", "valueFrom": module.mailhog_password_secret.arn, "keyVaultSecretId": module.mailhog_password_secret.key_vault_secret_id},
      { "name": "MAILHOG_USER", "valueFrom": module.mailhog_user_secret.arn, "keyVaultSecretId": module.mailhog_user_secret.key_vault_secret_id},
      { "name": "SLACK_BOT_TOKEN", "valueFrom": module.slack_bot_token_secret.arn, "keyVaultSecretId": module.slack_bot_token_secret.key_vault_secret_id},
      { "name": "SLACK_CLIENT_SECRET", "valueFrom": module.slack_client_secret_secret.arn, "keyVaultSecretId": module.slack_client_secret_secret.key_vault_secret_id},
      { "name": "SLACK_OAUTH_TOKEN", "valueFrom": module.slack_oauth_token_secret.arn, "keyVaultSecretId": module.slack_oauth_token_secret.key_vault_secret_id},
      { "name": "SLACK_SIGNING_SECRET", "valueFrom": module.slack_signing_secret_secret.arn, "keyVaultSecretId": module.slack_signing_secret_secret.key_vault_secret_id}
   ]
   
   // Azure (hackforla/incubator#320). Runs vrms/backend:dev, pushed by deploy-to-azure-backend.yml
   // in hackforla/VRMS, which this CI identity may restart. Reached through dev_router.
   azure_enabled          = true
   azure_project          = module.azure
   azure_ci_principal_ids = [module.cicd.azure_principal_id]
   azure_sidecar_enabled  = true

   hostname = module.dev_dns_entry.full_dns_name
   path = "/api/*"
   health_check_path = "/api/healthcheck"

   listener_priority = 400
} 


module "frontend_dev_service" {
   source = "../../modules/container"
   project_name = local.project_name
   environment = "dev"
   application_type = "frontend"

   launch_type = "ec2"
   network_mode = "bridge"

   container_port = 3000
   container_image = "${module.ecr_frontend.repository_url}:dev"
   container_environment = [
      { "name": "BACKEND_HOST", "value": "https://dev.vrms.io"},
      { "name": "BACKEND_PORT", "value": "4000"},
      { "name": "CLIENT_PORT", "value": "443"},
      { "name": "CLIENT_URL", "value": "https://dev.vrms.io"},
      { "name": "REACT_APP_PROXY", "value": "https://dev.vrms.io"}
   ]
   container_environment_secrets = [
      { "name": "REACT_APP_CUSTOM_REQUEST_HEADER", "valueFrom": module.custom_request_header_secret.arn, "keyVaultSecretId": module.custom_request_header_secret.key_vault_secret_id}
   ]
   
   // Azure (hackforla/incubator#320). Runs vrms/frontend:dev, pushed by
   // deploy-to-azure-frontend.yml in hackforla/VRMS. Reached through dev_router.
   azure_enabled          = true
   azure_project          = module.azure
   azure_ci_principal_ids = [module.cicd.azure_principal_id]
   azure_sidecar_enabled  = true

   hostname = module.dev_dns_entry.full_dns_name
   path = "/*"

   listener_priority = 401
} 
