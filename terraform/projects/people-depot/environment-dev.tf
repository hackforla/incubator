
module "dev_dns_entry" {
   source = "../../modules/dns-entry"
   subdomain = "peopledepot-dev"
   zone_id = var.vrms_zone_id

   // Served by the Azure Web App since hackforla/incubator#319.
   azure_web_app = module.backend_dev_service.azure_web_app
}

module "dev_database" {
   source = "../../modules/database"

  providers = {
    postgresql.azure = postgresql.azure
  }

   project_name = local.project_name_people_depot
   application_type = "backend"
   environment = "dev"

   // Copied from the RDS database in hackforla/incubator#319; the roles kept their names and
   // passwords.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

resource "random_password" "cookie_key" {
   length = 48
   special = false
}

module "backend_dev_api_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name_people_depot
   environment = "dev"
   name = "api-secret"

   // Moved from SSM in hackforla/incubator#319. The value is unchanged: the transfer script
   // found Key Vault already held it.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "backend_dev_service" {
   source = "../../modules/container"
   project_name = local.project_name_people_depot
   environment = "dev"
   application_type = "backend"
   
   // Azure only since hackforla/incubator#319: the ECS service, task definition, target group,
   // listener rule, log group and execution role were removed after the cutover. The task role
   // stays, because the credential sidecar assumes it.

   container_port = 8000
   container_environment = [
      // "True" so errors reach the logs. People Depot has no LOGGING setting of its own
      // (peopledepot.settings / settings_aws), and under Django's default logging a 500's
      // traceback goes to the console only when DEBUG is on, so with it off dev logged
      // nothing after startup. The cost: Django shows its debug error pages on dev's public
      // URL. Set back to "False" once People Depot logs errors itself. Only the exact string
      // "True" turns it on (settings.py).
      { "name": "DEBUG", "value": "True"},
      { "name": "SECRET_KEY", "value": random_password.cookie_key.result},
      { "name": "DJANGO_PORT", "value": "8000"},
      // Comma-separated: settings.py splits DJANGO_ALLOWED_HOSTS on ",". The azurewebsites.net name
      // is for App Service's health check; written out because this module's own output can't
      // feed its input.
      { "name": "DJANGO_ALLOWED_HOSTS", "value": "${module.dev_dns_entry.full_dns_name},hfla-people-depot-backend-dev.azurewebsites.net"},
      { "name": "SECURE_HSTS_SECONDS", "value": "31536000"},
      { "name": "SECURE_HSTS_INCLUDE_SUBDOMAINS", "value": "True"},
      { "name": "SECURE_HSTS_PRELOAD", "value": "True"},
      { "name": "SESSION_COOKIE_SECURE", "value": "True"},
      { "name": "CSRF_COOKIE_SECURE", "value": "True"},
      { "name": "SQL_USER", "value": module.dev_database.owner_username},
      { "name": "SQL_DATABASE", "value": module.dev_database.database},
      { "name": "DATABASE", "value": module.dev_database.database},
      { "name": "SQL_ENGINE", "value": "django.db.backends.postgresql"},
      { "name": "SQL_HOST", "value": module.dev_database.azure_host},
      { "name": "SQL_PORT", "value": module.dev_database.port},
      { "name": "COGNITO_DOMAIN", "value": "peopledepot"},
      { "name": "COGNITO_AWS_REGION", "value": "us-west-2"},
      { "name": "COGNITO_USER_POOL", "value": var.shared_user_pool_id},
   ]
   container_environment_secrets = [
      { "name": "SQL_PASSWORD", "keyVaultSecretId": module.dev_database.owner_password_key_vault_secret_id},
      { "name": "PEOPLE_DEPOT_API_SECRET", "keyVaultSecretId": module.backend_dev_api_secret.key_vault_secret_id},
   ]

   // Runs people-depot/backend:dev, pushed by deploy-to-azure.yml in hackforla/peopledepot,
   // which this CI identity may restart.
   //
   // The credential sidecar is on, as on every app: it assumes this container's task role, which
   // carries the shared Cognito pool's admin policy (cognito.tf). The app makes no AWS calls
   // today; it validates tokens against the pool's public keys.
   azure_project          = module.azure
   azure_ci_principal_ids = [module.people_depot_cicd.azure_principal_id]
   azure_sidecar_enabled  = true
} 

