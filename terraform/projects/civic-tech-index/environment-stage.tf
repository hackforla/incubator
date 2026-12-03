
module "stage_database_username_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "stage-database-username"
   value = " "
}


module "stage_database_password_secret" {
   source = "../../modules/secret"
   application_type = "backend"
   project_name = local.project_name
   name = "stage-database-password"
   value = " "
}



module "backend_stage_service" {
   source = "../../modules/container"
   project_name = local.project_name
   environment = "stage"
   application_type = "backend"
   
   launch_type = "ec2"
   network_mode = "bridge"
   
   container_port = 8000
   # 77845e0 is the commit the image was built from. Tags in this repository are mutable,
   # so pushing a different image under this tag changes what the next deployment runs.
   container_image = "${module.ecr_backend.repository_url}:77845e0"
   container_environment = [
      { "name": "POSTGRES_DATABASE", "value": "cti_stage"},
      { "name": "POSTGRES_HOST", "value": "incubator-prod-database.cewewwrvdqjn.us-west-2.rds.amazonaws.com"},
      { "name": "POSTGRES_PORT", "value": "5432"},
   ]
   container_environment_secrets = [
      { "name": "POSTGRES_USER", "valueFrom": module.stage_database_username_secret.arn},
      { "name": "POSTGRES_PASSWORD", "valueFrom": module.stage_database_password_secret.arn},
   ]
   
   // stage.api.civictechindex.org was the hostname until hackforla/incubator#183. It
   // never worked over HTTPS: the certificate on the listener is *.civictechindex.org,
   // a single-label wildcard that does not cover a three-label name, so TLS failed
   // before any request was made. api-stage is the same service by a spelling the
   // certificate covers. The DNS record for stage.api was deleted at the same time.
   hostname = "api-stage.civictechindex.org"
   path = "/*"
   health_check_path = "/status/"

   listener_priority = 500
} 

// The stage database on the shared Azure server only. The RDS database, cti_stage, was made
// by hand and isn't in Terraform; it is dropped once the Web App has run on Azure for a few
// days (hackforla/incubator#316). Its tables are in a schema named cti_stage, which the
// restore keeps, so every role's search_path points there and the app connects as the owner.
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
