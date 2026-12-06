
module "dev_dns_entry" {
   source = "../../modules/dns-entry"
   subdomain = "peopledepot-dev"
   zone_id = var.vrms_zone_id

   // Azure (hackforla/incubator#319): writes asuid.peopledepot-dev and binds the hostname to
   // the Web App. target = "azure" is the cutover.
   azure_enabled = true
   azure_web_app = module.backend_dev_service.azure_web_app
   target        = "aws"
}

module "dev_database" {
   source = "../../modules/database"

  providers = {
    postgresql       = postgresql
    postgresql.azure = postgresql.azure
  }

   project_name = local.project_name_people_depot
   application_type = "backend"
   environment = "dev"

   // The same database and roles on the Azure server, with the same passwords
   // (hackforla/incubator#319). The data is copied by hand before the Web App starts, because
   // the image runs migrate at startup and would otherwise create empty tables first.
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

   // Also in the Key Vault, so the transfer script can copy the SSM value into it before the
   // Web App starts (hackforla/incubator#319).
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "backend_dev_service" {
   source = "../../modules/container"
   project_name = local.project_name_people_depot
   environment = "dev"
   application_type = "backend"
   
   launch_type = "ec2"
   network_mode = "bridge"
   
   container_port = 8000
   container_image = "${module.people_depot_ecr_backend.repository_url}:dev"
   container_environment = [
      { "name": "DEBUG", "value": "False"},
      { "name": "SECRET_KEY", "value": random_password.cookie_key.result},
      { "name": "DJANGO_PORT", "value": "8000"},
      { "name": "DJANGO_ALLOWED_HOSTS", "value": module.dev_dns_entry.full_dns_name},
      { "name": "SECURE_HSTS_SECONDS", "value": "31536000"},
      { "name": "SECURE_HSTS_INCLUDE_SUBDOMAINS", "value": "True"},
      { "name": "SECURE_HSTS_PRELOAD", "value": "True"},
      { "name": "SESSION_COOKIE_SECURE", "value": "True"},
      { "name": "CSRF_COOKIE_SECURE", "value": "True"},
      { "name": "SQL_USER", "value": module.dev_database.owner_username},
      { "name": "SQL_DATABASE", "value": module.dev_database.database},
      { "name": "DATABASE", "value": module.dev_database.database},
      { "name": "SQL_ENGINE", "value": "django.db.backends.postgresql"},
      { "name": "SQL_HOST", "value": module.dev_database.host},
      { "name": "SQL_PORT", "value": module.dev_database.port},
      { "name": "COGNITO_DOMAIN", "value": "peopledepot"},
      { "name": "COGNITO_AWS_REGION", "value": "us-west-2"},
      { "name": "COGNITO_USER_POOL", "value": var.shared_user_pool_id},
   ]
   container_environment_secrets = [
      { "name": "SQL_PASSWORD", "valueFrom": module.dev_database.owner_password_arn, "keyVaultSecretId": module.dev_database.owner_password_key_vault_secret_id},
      { "name": "PEOPLE_DEPOT_API_SECRET", "valueFrom": module.backend_dev_api_secret.arn, "keyVaultSecretId": module.backend_dev_api_secret.key_vault_secret_id},
   ]

   // Azure (hackforla/incubator#319). Runs people-depot/backend:dev, pushed by
   // deploy-to-azure.yml in hackforla/peopledepot, which this CI identity may restart. The image
   // runs migrate at startup, so this was applied only after the data was copied.
   //
   // The credential sidecar is on, as on every app: it assumes this container's task role, which
   // carries the shared Cognito pool's admin policy (cognito.tf). The app makes no AWS calls
   // today; it validates tokens against the pool's public keys.
   azure_enabled          = true
   azure_project          = module.azure
   azure_ci_principal_ids = [module.people_depot_cicd.azure_principal_id]
   azure_sidecar_enabled  = true
   azure_container_environment = [
      { "name": "SQL_HOST", "value": module.dev_database.azure_host },
      // Comma-separated: settings.py splits DJANGO_ALLOWED_HOSTS on ",". The azurewebsites.net
      // name is for the pre-cutover check and App Service's health check; it is written out
      // because this module's own output can't feed its input.
      { "name": "DJANGO_ALLOWED_HOSTS", "value": "${module.dev_dns_entry.full_dns_name},hfla-people-depot-backend-dev.azurewebsites.net" },
   ]
   
   hostname = module.dev_dns_entry.full_dns_name
   path = "/*"

   listener_priority = 100
} 

