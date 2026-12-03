
module "civic_tech_jobs_fullstack_stage_dns_entry" {
  source    = "../../modules/dns-entry"
  subdomain = "stage"
  zone_id   = aws_route53_zone.this.zone_id

  // Served by the Azure Web App since hackforla/incubator#318.
  azure_enabled = true
  azure_web_app = module.civic_tech_jobs_fullstack_stage_service.azure_web_app
  target        = "azure"
}

module "civic_tech_jobs_stage_database" {
  source           = "../../modules/database"

  providers = {
    postgresql       = postgresql
    postgresql.azure = postgresql.azure
  }

  project_name     = local.project_name_civic_tech_jobs
  application_type = "fullstack"
  environment      = "stage"

  // Azure only since hackforla/incubator#318. aws_enabled = false dropped the RDS database,
  // its three roles and their SSM parameters after the cutover. The Azure database was copied
  // from it, and the roles kept their names and passwords.
  aws_enabled   = false
  azure_enabled = true
  key_vault_id  = module.azure.key_vault_id
}

resource "random_password" "cookie_key" {
  length  = 48
  special = false
}


module "civic_tech_jobs_fullstack_stage_service" {
  source           = "../../modules/container"
  project_name     = local.project_name_civic_tech_jobs
  environment      = "stage"
  application_type = "fullstack"

  // Azure only since hackforla/incubator#318: the ECS service, task definition, target group,
  // listener rule, log group and IAM roles were removed after the cutover. Runs
  // civic-tech-jobs/fullstack:stage, pushed by deploy-to-azure.yml in hackforla/CivicTechJobs,
  // which this CI identity may restart.
  aws_enabled            = false
  azure_enabled          = true
  azure_project          = module.azure
  azure_ci_principal_ids = [module.civic_tech_jobs_cicd.azure_principal_id]

  container_port = 8000
  container_environment = [
    { "name" : "DEBUG", "value" : "False" },
    { "name" : "ENVIRON", "value" : "stage" },
    { "name" : "SECRET_KEY", "value" : random_password.cookie_key.result },
    // Django rejects any Host it doesn't list; App Service health-checks the app on its
    // azurewebsites.net name. Written out because this module's own output can't feed its input.
    { "name" : "DJANGO_ALLOWED_HOSTS", "value" : "${module.civic_tech_jobs_fullstack_stage_dns_entry.full_dns_name} hfla-civic-tech-jobs-fullstack-stage.azurewebsites.net" },
    { "name" : "SQL_ENGINE", "value" : "django.db.backends.postgresql" },
    { "name" : "SQL_DATABASE", "value" : module.civic_tech_jobs_stage_database.database },
    { "name" : "SQL_USER", "value" : module.civic_tech_jobs_stage_database.owner_username },
    { "name" : "SQL_HOST", "value" : module.civic_tech_jobs_stage_database.azure_host },
    { "name" : "SQL_PORT", "value" : module.civic_tech_jobs_stage_database.port },

    { "name" : "DJANGO_PORT", "value" : "8000" },
    { "name" : "DATABASE", "value" : module.civic_tech_jobs_stage_database.database },


    { "name" : "CSRF_COOKIE_SECURE", "value" : "False" },
    { "name" : "SESSION_COOKIE_SECURE", "value" : "False" },
    { "name" : "SECURE_SSL_REDIRECT", "value" : "False" },
    { "name" : "HSTS_ENABLED", "value" : "False" },

    { "name" : "COGNITO_DOMAIN", "value" : "peopledepot" },
    { "name" : "COGNITO_AWS_REGION", "value" : "us-west-2" },
    { "name" : "COGNITO_USER_POOL", "value" : "us-west-2_Fn4rkZpuB" },
  ]
  container_environment_secrets = [
    { "name" : "SQL_PASSWORD", "keyVaultSecretId" : module.civic_tech_jobs_stage_database.owner_password_key_vault_secret_id },
  ]
}

