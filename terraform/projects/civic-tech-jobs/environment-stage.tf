
module "civic_tech_jobs_fullstack_stage_dns_entry" {
  source    = "../../modules/dns-entry"
  subdomain = "stage"
  zone_id   = aws_route53_zone.this.zone_id

  // Azure (hackforla/incubator#318): writes asuid.stage and binds the hostname to the Web App.
  // target = "azure" is the cutover.
  azure_enabled = true
  azure_web_app = module.civic_tech_jobs_fullstack_stage_service.azure_web_app
  target        = "aws"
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

  // The same database and roles on the Azure server, with the same passwords
  // (hackforla/incubator#318). The data is copied by hand before the Web App starts, because
  // the image runs migrate at startup and would otherwise create empty tables first.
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

  launch_type = "ec2"
  network_mode = "bridge"

  container_port  = 8000
  container_image = "${module.civic_tech_jobs_ecr_fullstack.repository_url}:stage"
  container_environment = [
    { "name" : "DEBUG", "value" : "False" },
    { "name" : "ENVIRON", "value" : "stage" },
    { "name" : "SECRET_KEY", "value" : random_password.cookie_key.result },
    { "name" : "DJANGO_ALLOWED_HOSTS", "value" : module.civic_tech_jobs_fullstack_stage_dns_entry.full_dns_name },
    { "name" : "SQL_ENGINE", "value" : "django.db.backends.postgresql" },
    { "name" : "SQL_DATABASE", "value" : module.civic_tech_jobs_stage_database.database },
    { "name" : "SQL_USER", "value" : module.civic_tech_jobs_stage_database.owner_username },
    { "name" : "SQL_HOST", "value" : module.civic_tech_jobs_stage_database.host },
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
    { "name" : "SQL_PASSWORD", "valueFrom" : module.civic_tech_jobs_stage_database.owner_password_arn, "keyVaultSecretId" : module.civic_tech_jobs_stage_database.owner_password_key_vault_secret_id },
  ]

  // Azure (hackforla/incubator#318). Runs civic-tech-jobs/fullstack:stage, pushed by
  // deploy-to-azure.yml in hackforla/CivicTechJobs, which this CI identity may restart.
  // The image runs migrate at startup, so this was applied only after the data was copied.
  azure_enabled          = true
  azure_project          = module.azure
  azure_ci_principal_ids = [module.civic_tech_jobs_cicd.azure_principal_id]
  azure_container_environment = [
    { "name" : "SQL_HOST", "value" : module.civic_tech_jobs_stage_database.azure_host },
    // Django rejects any Host it doesn't list, and the app is checked on its azurewebsites.net
    // name before the cutover, and health-checked by App Service. The name is written out
    // because this module's own output can't feed its input.
    { "name" : "DJANGO_ALLOWED_HOSTS", "value" : "${module.civic_tech_jobs_fullstack_stage_dns_entry.full_dns_name} hfla-civic-tech-jobs-fullstack-stage.azurewebsites.net" },
  ]

  hostname = module.civic_tech_jobs_fullstack_stage_dns_entry.full_dns_name
  path     = "/*"

  listener_priority = 200
}

