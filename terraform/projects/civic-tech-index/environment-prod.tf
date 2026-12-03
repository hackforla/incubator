
module "prod_database_username_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "prod-database-username"
   value = " "
}


module "prod_database_password_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "prod-database-password"
   value = " "
}



module "backend_prod_service" {
   source = "../../modules/container"
   project_name = local.project_name
   environment = "prod"
   application_type = "backend"
   
   launch_type = "ec2"
   network_mode = "bridge"
   
   container_port = 8000
   # 77845e0 is the commit the image was built from. Tags in this repository are mutable,
   # so pushing a different image under this tag changes what the next deployment runs.
   container_image = "${module.ecr_backend.repository_url}:77845e0"
   container_environment = [
      { "name": "POSTGRES_DATABASE", "value": "cti_prod"},
      { "name": "POSTGRES_HOST", "value": "incubator-prod-database.cewewwrvdqjn.us-west-2.rds.amazonaws.com"},
      { "name": "POSTGRES_PORT", "value": "5432"},
   ]
   container_environment_secrets = [
      { "name": "POSTGRES_USER", "valueFrom": module.prod_database_username_secret.arn, "keyVaultSecretId": module.prod_database.owner_username_key_vault_secret_id},
      { "name": "POSTGRES_PASSWORD", "valueFrom": module.prod_database_password_secret.arn, "keyVaultSecretId": module.prod_database.owner_password_key_vault_secret_id},
   ]

   // Azure (hackforla/incubator#317). The app logs in as the owner role, which owns the
   // cti_prod schema restored from RDS; the role's search_path points the app at it.
   // ECS keeps serving api.civictechindex.org until the cutover, then this half is removed.
   azure_enabled   = true
   azure_project   = module.azure
   azure_image_tag = "77845e0"
   azure_container_environment = [
      { "name": "POSTGRES_DATABASE", "value": module.prod_database.database },
      { "name": "POSTGRES_HOST", "value": module.prod_database.azure_host },
   ]
   
   hostname = "api.civictechindex.org"
   path = "/*"
   health_check_path = "/status/"

   listener_priority = 501
}

// The prod database on the shared Azure server only. The RDS database, cti_prod, was made by
// hand and isn't in Terraform; it is dropped by hand after the cutover (hackforla/incubator#317).
// Its tables are in a schema named cti_prod, which the restore keeps, so every role's
// search_path points there and the app connects as the owner.
module "prod_database" {
  source           = "../../modules/database"
  project_name     = local.project_name
  application_type = "backend"
  environment      = "prod"

  aws_enabled   = false
  azure_enabled = true
  key_vault_id  = module.azure.key_vault_id
  search_path   = ["cti_prod"]

  providers = {
    postgresql       = postgresql
    postgresql.azure = postgresql.azure
  }
}
