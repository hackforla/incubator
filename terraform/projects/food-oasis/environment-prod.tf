// The production hostnames, under both domains, bare domains included (hackforla/devops#238).
// Both zones are live in this account since foodoasis.net's nameservers moved here
// (hackforla/incubator#294).
//
// Each name is bound to the prod Web App (hackforla/incubator#322) and points where its entry
// below says: "aws" (the load balancer) or "azure" (the Web App). The cutover flips one name at
// a time, under both domains, because each name moved to Azure issues two managed certificates
// on the same app, and three at once failed with a 409 on hackforla/incubator#321. The bare
// domains are the first pair.
locals {
  food_oasis_prod_apex_target = "azure"

  food_oasis_prod_targets = {
    www        = "azure"
    la         = "azure"
    losangeles = "azure"
    hi         = "azure"
    hawaii     = "azure"
    mck        = "azure"
    mckinney   = "azure"
    sb         = "azure"
  }
}

module "food_oasis_prod_dns_net" {
  for_each  = local.food_oasis_prod_targets
  source    = "../../modules/dns-entry"
  subdomain = each.key
  zone_id   = aws_route53_zone.this.zone_id

  azure_enabled = true
  azure_web_app = module.food_oasis_fullstack_prod_service.azure_web_app
  target        = each.value
}

module "food_oasis_prod_dns_la" {
  for_each  = local.food_oasis_prod_targets
  source    = "../../modules/dns-entry"
  subdomain = each.key
  zone_id   = aws_route53_zone.foodoasis_la.zone_id

  azure_enabled = true
  azure_web_app = module.food_oasis_fullstack_prod_service.azure_web_app
  target        = each.value
}

// The bare domains. On Azure each becomes an A record to the Web App's inbound IP (the shared
// plan's), which is why the Web App has azure_apex. The load balancer is IPv4 only, so there is
// no AAAA alias while they point at it.
module "food_oasis_prod_apex_net" {
  source  = "../../modules/dns-entry"
  apex    = true
  zone_id = aws_route53_zone.this.zone_id

  azure_enabled = true
  azure_web_app = module.food_oasis_fullstack_prod_service.azure_web_app
  target        = local.food_oasis_prod_apex_target
}

module "food_oasis_prod_apex_la" {
  source  = "../../modules/dns-entry"
  apex    = true
  zone_id = aws_route53_zone.foodoasis_la.zone_id

  azure_enabled = true
  azure_web_app = module.food_oasis_fullstack_prod_service.azure_web_app
  target        = local.food_oasis_prod_apex_target
}

// The bare domains were declared in dns.tf and dns-foodoasis-la.tf. The module keeps the
// zone's own name for an apex record, so these move with no change.
moved {
  from = aws_route53_record.apex
  to   = module.food_oasis_prod_apex_net.aws_route53_record.apex[0]
}

moved {
  from = aws_route53_record.foodoasis_la_apex
  to   = module.food_oasis_prod_apex_la.aws_route53_record.apex[0]
}

// These names were Heroku CNAMEs in dns.tf and dns-foodoasis-la.tf. The module writes the
// record name without the domain, which forces a replacement even with these blocks, but
// they make Terraform delete each old record before creating its new one. Without them the
// two happen in no fixed order, and Route 53 refuses a create while a record with the same
// name still exists.
moved {
  from = aws_route53_record.heroku["www"]
  to   = module.food_oasis_prod_dns_net["www"].aws_route53_record.www
}

moved {
  from = aws_route53_record.heroku["la"]
  to   = module.food_oasis_prod_dns_net["la"].aws_route53_record.www
}

moved {
  from = aws_route53_record.heroku["losangeles"]
  to   = module.food_oasis_prod_dns_net["losangeles"].aws_route53_record.www
}

moved {
  from = aws_route53_record.heroku["hi"]
  to   = module.food_oasis_prod_dns_net["hi"].aws_route53_record.www
}

moved {
  from = aws_route53_record.heroku["hawaii"]
  to   = module.food_oasis_prod_dns_net["hawaii"].aws_route53_record.www
}

moved {
  from = aws_route53_record.heroku["mck"]
  to   = module.food_oasis_prod_dns_net["mck"].aws_route53_record.www
}

moved {
  from = aws_route53_record.heroku["mckinney"]
  to   = module.food_oasis_prod_dns_net["mckinney"].aws_route53_record.www
}

moved {
  from = aws_route53_record.heroku["sb"]
  to   = module.food_oasis_prod_dns_net["sb"].aws_route53_record.www
}

moved {
  from = aws_route53_record.foodoasis_la_www
  to   = module.food_oasis_prod_dns_la["www"].aws_route53_record.www
}

// postgis for neighborhood lookups (ST_* functions); earthdistance for location search,
// which uses its point <@> point operator. earthdistance brings cube with it, so cube is
// not listed. No Food Oasis migration creates either of the last two.
module "food_oasis_prod_database" {
  source           = "../../modules/database"

  providers = {
    postgresql       = postgresql
    postgresql.azure = postgresql.azure
  }

  project_name     = local.project_name_food_oasis
  application_type = "fullstack"
  environment      = "prod"
  extensions       = ["postgis", "earthdistance"]

  // The same database, roles and extensions on the Azure server, with the same passwords
  // (hackforla/incubator#322). Empty until the data copy at cutover.
  azure_enabled = true
  key_vault_id  = module.azure.key_vault_id
}

// Signs login tokens. A new value rather than Heroku production's, which signs everyone out
// at cutover. Stored in SSM so the container reads it as a secret; the execution role can
// read /food-oasis/*.
module "food_oasis_prod_jwt_secret" {
  source           = "../../modules/secret"
  project_name     = local.project_name_food_oasis
  application_type = "fullstack"
  environment      = "prod"
  name             = "jwt-secret"

  // The same value in Key Vault, so logins survive the move (hackforla/incubator#322).
  azure_enabled = true
  key_vault_id  = module.azure.key_vault_id
}

// Production for every region under both domains, bare domains included. Configured as
// staging, apart from the image, place index, CORS, database and hosts.
//
// Priority 601 must stay higher than staging's 600, so staging's dev* names match first.
//
// The image does not run migrations at startup; the Food Oasis team runs them, as _owner,
// which is why the app connects as _owner too.
module "food_oasis_fullstack_prod_service" {
  source           = "../../modules/container"
  project_name     = local.project_name_food_oasis
  environment      = "prod"
  application_type = "fullstack"

  launch_type  = "ec2"
  network_mode = "bridge"

  container_port    = 5001
  health_check_path = "/health"
  container_image   = "${module.food_oasis_ecr_fullstack.repository_url}:prod"

  // As in staging: with NODE_ENV=production, /health answers the load balancer's plain-HTTP
  // check with a 302 to HTTPS. Without this, ECS replaces the task every few minutes.
  health_check_matcher = "200,302"

  // Do not set DATABASE_URL, which overrides POSTGRES_*. Do not set AWS_ACCESS_KEY_ID,
  // AWS_SECRET_ACCESS_KEY, AWS_PROFILE or IDENTITY_POOL_ID: the SDK's default credential
  // chain checks keys and profile before the task role, and IDENTITY_POOL_ID switches
  // address search to Cognito (hackforla/incubator#277).
  //
  // No CORS_ALLOWED_ORIGINS: Heroku production sets none, because the client is served from
  // the same origin as the API (hackforla/devops#236).
  container_environment = [
    // Heroku set NODE_ENV=production implicitly; here it must be explicit.
    { "name" : "NODE_ENV", "value" : "production" },
    { "name" : "PORT", "value" : "5001" },

    { "name" : "POSTGRES_HOST", "value" : module.food_oasis_prod_database.host },
    { "name" : "POSTGRES_PORT", "value" : module.food_oasis_prod_database.port },
    { "name" : "POSTGRES_DATABASE", "value" : module.food_oasis_prod_database.database },
    { "name" : "POSTGRES_USERNAME", "value" : module.food_oasis_prod_database.owner_username },
    // incubator-prod-database sets rds.force_ssl = 1. The app uses SSL unless this is "false".
    { "name" : "POSTGRES_SSL", "value" : "true" },

    { "name" : "AWS_REGION", "value" : "us-west-2" },
    { "name" : "PLACE_INDEX_NAME", "value" : aws_location_place_index.this["prod"].index_name },

    // Heroku production's values, which match staging's.
    { "name" : "EMAIL_USER", "value" : "donotreply@foodoasis.net" },
    { "name" : "CONTACT_US_LA", "value" : "foodoasis@hackforla.org" },
    { "name" : "CONTACT_US_HAWAII", "value" : "info@alohaharvest.org" },
  ]
  container_environment_secrets = [
    {
      "name" : "POSTGRES_PASSWORD",
      "valueFrom" : module.food_oasis_prod_database.owner_password_arn,
      "keyVaultSecretId" : module.food_oasis_prod_database.owner_password_key_vault_secret_id
    },
    {
      "name" : "JWT_SECRET",
      "valueFrom" : module.food_oasis_prod_jwt_secret.arn,
      "keyVaultSecretId" : module.food_oasis_prod_jwt_secret.key_vault_secret_id
    },
  ]

  // With the path condition that is five values, the most one listener rule takes.
  hostname             = "*.foodoasis.net"
  additional_host_urls = ["foodoasis.net", "*.foodoasis.la", "foodoasis.la"]
  path                 = "/*"

  listener_priority = 601

  // Azure (hackforla/incubator#322), as in staging. Runs food-oasis/fullstack:prod, copied from
  // ECR with the image ECS runs (49907d3, same digest); later deploys come from
  // deploy-to-azure.yml in hackforla/food-oasis once DEPLOY_PROD is "true". azure_apex gives the
  // Web App prevent_destroy: both bare domains' A records point at the plan's inbound IP.
  azure_enabled          = true
  azure_project          = module.azure
  azure_ci_principal_ids = [module.food_oasis_cicd.azure_principal_id]
  azure_sidecar_enabled  = true
  azure_apex             = true
  azure_container_environment = [
    { "name" : "POSTGRES_HOST", "value" : module.food_oasis_prod_database.azure_host },
  ]
}

// Email through SES as donotreply@foodoasis.net.
module "food_oasis_prod_ses" {
  source         = "../../modules/ses-container-permissions"
  name           = "food-oasis-prod-ses-send"
  task_role_name = module.food_oasis_fullstack_prod_service.task_role_name
  identity_arns  = [module.ses_foodoasis_net.arn]

  tags = {
    project = local.project_name_food_oasis
  }
}

// Address search on the prod place index.
resource "aws_iam_role_policy_attachment" "food_oasis_prod_location" {
  role       = module.food_oasis_fullstack_prod_service.task_role_name
  policy_arn = aws_iam_policy.location_search["prod"].arn
}
