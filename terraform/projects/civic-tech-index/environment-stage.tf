// Civic Tech Index stage runs on Azure only, since hackforla/incubator#316. Its ECS service,
// task definition, target group, listener rule, log group and IAM roles were removed after the
// cutover, along with the two SSM parameters that held the old RDS login.
module "backend_stage_service" {
  source           = "../../modules/container"
  project_name     = local.project_name
  environment      = "stage"
  application_type = "backend"

  aws_enabled   = false
  azure_enabled = true
  azure_project = module.azure
  # 77845e0 is the commit the image was built from, copied from ECR with its digest. Tags in
  # the registry are mutable, so pushing a different image under this tag changes what the
  # next restart runs.
  azure_image_tag = "77845e0"

  container_port = 8000
  container_environment = [
    { "name" : "POSTGRES_DATABASE", "value" : module.stage_database.database },
    { "name" : "POSTGRES_HOST", "value" : module.stage_database.azure_host },
    { "name" : "POSTGRES_PORT", "value" : "5432" },
  ]
  // The app logs in as the owner role, which owns the cti_stage schema restored from RDS; the
  // role's search_path points the app at it.
  container_environment_secrets = [
    { "name" : "POSTGRES_USER", "keyVaultSecretId" : module.stage_database.owner_username_key_vault_secret_id },
    { "name" : "POSTGRES_PASSWORD", "keyVaultSecretId" : module.stage_database.owner_password_key_vault_secret_id },
  ]

  // A static page: it shows Django is up, not that the database is reachable.
  // /api/organizations/ is the check that reads data.
  health_check_path = "/status/"
}

// The stage database on the shared Azure server. The RDS database it was copied from was made
// by hand, outside Terraform, and was dropped after the cutover (hackforla/incubator#316). Its
// tables are in a schema named cti_stage, which the restore kept, so every role's search_path
// points there and the app connects as the owner.
module "stage_database" {
  source           = "../../modules/database"
  project_name     = local.project_name
  application_type = "backend"
  environment      = "stage"

  aws_enabled   = false
  azure_enabled = true
  key_vault_id  = module.azure.key_vault_id
  search_path   = ["cti_stage"]

  providers = {
    postgresql       = postgresql
    postgresql.azure = postgresql.azure
  }
}
