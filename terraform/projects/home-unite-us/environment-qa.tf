
module "qa_dns_entry" {
   source = "../../modules/dns-entry"
   subdomain = "qa1"
   zone_id = aws_route53_zone.this.zone_id

   // Azure (hackforla/incubator#321): writes asuid.qa1 and binds the hostname to the Web App.
   // target = "azure" is the cutover.
   azure_enabled = true
   azure_web_app = module.qa_service.azure_web_app
   target        = "aws"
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

   // Also on the shared Azure server since hackforla/incubator#321, with the same role names and
   // passwords. The data is copied by hand before qa's Web App first starts, because the app
   // creates its tables and seeds them at startup.
   azure_enabled = true
   key_vault_id  = module.azure.key_vault_id
}

module "db_url_qa" {
    source = "../../modules/secret"
    project_name = local.project_name
    application_type = "fullstack"
    environment = "qa"
    value = "postgresql+psycopg2://${module.database_dev.owner_username}:${module.database_dev.owner_password}@${module.database_dev.host}:${module.database_dev.port}/${module.database_dev.database}"
    name = "database_url"
}

// qa's DATABASE_URL on Azure. A separate secret rather than azure_enabled on db_url_qa, because the
// two stores need different hosts and the secret module writes one value to both. The password is
// URL-encoded here: it can contain "#", which most URL parsers read as the start of a fragment. The
// SSM value above is left as it is until the AWS half is removed. See hackforla/incubator#321.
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

   launch_type = "ec2"
   network_mode = "bridge"
   
   container_port = 80
   container_image = "${module.ecr_fullstack.repository_url}:qa"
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
      { "name": "DATABASE_URL", "valueFrom": module.db_url_qa.arn, "keyVaultSecretId": module.db_url_qa_azure.key_vault_secret_id},
   ]

   // Checks the API, not "/": nginx keeps serving the static bundle when the API process is dead.
   // Applies to the load balancer's target group too.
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

   hostname = module.qa_dns_entry.full_dns_name
   path = "/*"

   listener_priority = 300
} 


resource "aws_iam_role_policy_attachment" "test-attach" {
  role       = module.qa_service.task_role_name
  policy_arn = "arn:aws:iam::aws:policy/AmazonCognitoPowerUser"
}
