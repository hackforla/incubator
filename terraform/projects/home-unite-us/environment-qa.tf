
module "qa_dns_entry" {
   source = "../../modules/dns-entry"
   subdomain = "qa1"
   zone_id = aws_route53_zone.this.zone_id

   // Served by the Azure Web App since hackforla/incubator#321.
   azure_enabled = true
   azure_web_app = module.qa_service.azure_web_app
   target        = "azure"
}

module "database_dev" {
   source = "../../modules/database"

  providers = {
    postgresql       = postgresql
    postgresql.azure = postgresql.azure
  }

   project_name = local.project_name
   application_type = "fullstack"
   environment = "qa"

   // Azure only since hackforla/incubator#321. aws_enabled = false dropped the RDS database, its
   // three roles and their SSM parameters after the cutover. The Azure database was copied from
   // it, and the roles kept their names and passwords.
   aws_enabled   = false
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

// qa's DATABASE_URL, in Key Vault only. The SSM parameter it replaced (db_url_qa, pointing at RDS)
// was removed after the cutover. The password is URL-encoded: it can contain "#", which most URL
// parsers read as the start of a fragment. See hackforla/incubator#321.
module "db_url_qa_azure" {
    source = "../../modules/secret"
    project_name = local.project_name
    application_type = "fullstack"
    environment = "qa"
    value = "postgresql+psycopg2://${module.database_dev.owner_username}:${urlencode(module.database_dev.owner_password)}@${module.database_dev.azure_host}:${module.database_dev.port}/${module.database_dev.database}"
    name = "database_url"

    aws_enabled   = false
    azure_enabled = true
    key_vault_id  = module.azure.key_vault_id
}


module "qa_service" {
   source = "../../modules/container"
   project_name = local.project_name
   environment = "qa"
   application_type = "fullstack"

   // Azure only since hackforla/incubator#321: the ECS service, task definition, target group,
   // listener rule, log group and execution role were removed after the cutover. The task role
   // stays, because the credential sidecar assumes it.
   aws_enabled = false

   container_port = 80
   container_environment = [
      { "name": "APP_ENVIRONMENT", "value": "dev"},
      { "name": "COGNITO_CLIENT_ID", "value": aws_cognito_user_pool_client.homeuniteus.id},
      { "name": "COGNITO_CLIENT_SECRET", "value": aws_cognito_user_pool_client.homeuniteus.client_secret},
      { "name": "COGNITO_REGION", "value": "us-west-2"},
      { "name": "COGNITO_REDIRECT_URI", "value": "https://${module.qa_dns_entry.full_dns_name}/signin"},
      { "name": "COGNITO_USER_POOL_ID", "value": aws_cognito_user_pool.homeuniteus.id},
      { "name": "COGNITO_ENDPOINT_URL", "value": "https://home-unite-us.auth.us-west-2.amazoncognito.com"},
      { "name": "COGNITO_ACCESS_ID", "value": ""},
      { "name": "COGNITO_ACCESS_KEY", "value": ""},
      { "name": "HUU_ENVIRONMENT", "value": "dev"},
      { "name": "ROOT_URL", "value": "https://${module.qa_dns_entry.full_dns_name}"},
      { "name": "LOG_LEVEL", "value": "INFO"}
   ]
   container_environment_secrets = [
      { "name": "DATABASE_URL", "keyVaultSecretId": module.db_url_qa_azure.key_vault_secret_id},
   ]

   // Checks the API, not "/": nginx keeps serving the static bundle when the API process is dead.
   health_check_path = "/api/health/"

   // Azure (hackforla/incubator#321). Runs home-unite-us/fullstack:qa, copied from ECR with the image
   // ECS ran; later deploys come from deploy-to-azure.yml in hackforla/HomeUniteUs, which this CI
   // identity may restart. The app creates and seeds its tables at startup, so this was applied only
   // after the data was copied. The sidecar gives boto3 this container's task role, which carries
   // AmazonCognitoPowerUser (below).
   azure_enabled          = true
   azure_project          = module.azure
   azure_ci_principal_ids = [module.cicd_integration.azure_principal_id]
   azure_sidecar_enabled  = true
   azure_container_environment = [
      // boto3 (botocore 1.35 in the image) reads its region only from AWS_DEFAULT_REGION, and the app
      // creates its Cognito client without one. ECS sets this in every container; App Service doesn't,
      // and the AWS_REGION the sidecar settings add isn't read by this botocore.
      { "name": "AWS_DEFAULT_REGION", "value": "us-west-2"},
   ]
}


resource "aws_iam_role_policy_attachment" "test-attach" {
  role       = module.qa_service.task_role_name
  policy_arn = "arn:aws:iam::aws:policy/AmazonCognitoPowerUser"
}
