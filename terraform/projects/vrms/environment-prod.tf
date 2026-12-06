# module "prod_dns_entry" {
#    source = "../../modules/dns-entry"
#    subdomain = "www"
#    zone_id = "Z0420800PGQ9JP6DM9EX"
# }

# module "prod_root_dns_entry" {
#    source = "../../modules/dns-entry"
#    subdomain = "www"
#    zone_id = "Z0420800PGQ9JP6DM9EX"
# }

module "prod_database_url_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "prod-database-url"
   value = " "

   // Also in the Key Vault (hackforla/incubator#320). Created holding the placeholder; the real
   // value is copied from SSM by the transfer script.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}


module "backend_prod_service" {
   source = "../../modules/container"
   project_name = local.project_name
   environment = "prod"
   application_type = "backend"
   
   launch_type = "ec2"
   network_mode = "bridge"
   
   container_port = 4000
   container_image = "${module.ecr_backend.repository_url}:prod"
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
      { "name": "DATABASE_URL", "valueFrom": module.prod_database_url_secret.arn, "keyVaultSecretId": module.prod_database_url_secret.key_vault_secret_id},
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
   
   // Azure (hackforla/incubator#320). Runs vrms/backend:prod, copied from ECR with the image
   // prod ran on ECS (aaf6c19); later deploys come from deploy-to-azure-backend.yml in hackforla/VRMS,
   // which this CI identity may restart. Reached through prod_router.
   azure_enabled          = true
   azure_project          = module.azure
   azure_ci_principal_ids = [module.cicd.azure_principal_id]
   azure_sidecar_enabled  = true

   hostname = "vrms.io"
   additional_host_urls = ["www.vrms.io"]
   path = "/api/*"
   health_check_path = "/api/healthcheck"

   listener_priority = 402
} 


module "frontend_prod_service" {
   source = "../../modules/container"
   project_name = local.project_name
   environment = "prod"
   application_type = "frontend"

   launch_type = "ec2"
   network_mode = "bridge"
   
   container_port = 3000
   container_image = "${module.ecr_frontend.repository_url}:prod"
   container_environment = [
      { "name": "BACKEND_HOST", "value": "https://vrms.io"},
      { "name": "BACKEND_PORT", "value": "4000"},
      { "name": "CLIENT_PORT", "value": "443"},
      { "name": "CLIENT_URL", "value": "https://vrms.io"},
      { "name": "REACT_APP_PROXY", "value": "https://vrms.io"}
   ]
   container_environment_secrets = [
      { "name": "REACT_APP_CUSTOM_REQUEST_HEADER", "valueFrom": module.custom_request_header_secret.arn, "keyVaultSecretId": module.custom_request_header_secret.key_vault_secret_id}
   ]
   
   // Azure (hackforla/incubator#320). Runs vrms/frontend:prod, copied from ECR with the image
   // prod ran on ECS (aaf6c19); later deploys come from deploy-to-azure-frontend.yml in hackforla/VRMS,
   // which this CI identity may restart. Reached through prod_router.
   azure_enabled          = true
   azure_project          = module.azure
   azure_ci_principal_ids = [module.cicd.azure_principal_id]
   azure_sidecar_enabled  = true

   hostname = "vrms.io"
   additional_host_urls = ["www.vrms.io"]

   path = "/*"

   listener_priority = 403
}

// The prod router: vrms.io and www.vrms.io are bound to this nginx app, which forwards /api/ to
// the backend and the rest to the frontend, as listener rules 402 and 403 do on AWS. apex = true
// gives it prevent_destroy: vrms.io's A record points at the plan's inbound IP, and recreating
// the app must not be possible by accident. See modules/azure-router and hackforla/incubator#320.
module "prod_router" {
  source        = "../../modules/azure-router"
  project_name  = local.project_name
  environment   = "prod"
  azure_project = module.azure
  image_tag     = "15620a1" // utilities/nginx-router, pushed by build-nginx-router.yml
  apex          = true
  routes = [
    { path = "/api/", upstream_host = module.backend_prod_service.azure_default_hostname },
    { path = "/", upstream_host = module.frontend_prod_service.azure_default_hostname },
  ]
}

// vrms.io and www.vrms.io, moved here from dns.tf for the move to Azure (hackforla/incubator#320).
// azure_enabled binds each hostname to the router; target = "azure" is the cutover, at which the
// apex becomes an A record to the router's inbound IP.
module "prod_apex_dns" {
  source        = "../../modules/dns-entry"
  zone_id       = aws_route53_zone.this.zone_id
  apex          = true
  azure_enabled = true
  azure_web_app = module.prod_router.azure_web_app
  target        = "aws"
}

module "prod_www_dns" {
  source        = "../../modules/dns-entry"
  zone_id       = aws_route53_zone.this.zone_id
  subdomain     = "www"
  azure_enabled = true
  azure_web_app = module.prod_router.azure_web_app
  target        = "aws"
}

// The apex keeps its name in the module ("vrms.io"), so it moves without replacement. www's name
// becomes "www" rather than "www.vrms.io", which Terraform treats as a replacement: this block makes
// it delete before create. No [0] on www: dns-entry's own moved block carries it on to www[0].
moved {
  from = aws_route53_record.apex
  to   = module.prod_apex_dns.aws_route53_record.apex[0]
}

moved {
  from = aws_route53_record.www
  to   = module.prod_www_dns.aws_route53_record.www
}
