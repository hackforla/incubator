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

  // Azure only since hackforla/incubator#322. aws_enabled = false dropped the RDS database,
  // its three roles and their SSM parameters after the cutover; the Azure database was copied
  // from it on 2026-12-07 and has the same roles and passwords.
  aws_enabled   = false
  azure_enabled = true
  key_vault_id  = module.azure.key_vault_id
}

// Signs login tokens. A new value rather than Heroku production's, which signed everyone out
// at the Heroku cutover. In Key Vault only since hackforla/incubator#322, which removed the SSM
// copy after the Azure cutover; the value is unchanged, so logins survived that move.
module "food_oasis_prod_jwt_secret" {
  source           = "../../modules/secret"
  project_name     = local.project_name_food_oasis
  application_type = "fullstack"
  environment      = "prod"
  name             = "jwt-secret"

  aws_enabled   = false
  azure_enabled = true
  key_vault_id  = module.azure.key_vault_id
}

// Production for every region under both domains, bare domains included, an Azure Web App
// since hackforla/incubator#322. Configured as staging, apart from the image, place index,
// CORS and database. The ECS service it replaced, its task definition, target group, listener
// rule (priority 601), log group and execution role were removed after the cutover. The task
// role stays: the credential sidecar assumes it, and it carries the SES and Amazon Location
// policies below.
//
// The image does not run migrations at startup; the Food Oasis team runs them, as _owner,
// which is why the app connects as _owner too.
module "food_oasis_fullstack_prod_service" {
  source           = "../../modules/container"
  project_name     = local.project_name_food_oasis
  environment      = "prod"
  application_type = "fullstack"

  aws_enabled = false

  container_port = 5001
  // As in staging: App Service's health check accepts /health despite the HTTPS redirect.
  health_check_path = "/health"

  // Do not set DATABASE_URL, which overrides POSTGRES_*. Do not set AWS_ACCESS_KEY_ID,
  // AWS_SECRET_ACCESS_KEY, AWS_PROFILE or IDENTITY_POOL_ID: the SDK's default credential
  // chain checks keys and profile before the sidecar, and IDENTITY_POOL_ID switches
  // address search to Cognito (hackforla/incubator#277).
  //
  // No CORS_ALLOWED_ORIGINS: Heroku production set none, because the client is served from
  // the same origin as the API (hackforla/devops#236).
  container_environment = [
    // Heroku set NODE_ENV=production implicitly; here it must be explicit.
    { "name" : "NODE_ENV", "value" : "production" },
    { "name" : "PORT", "value" : "5001" },

    { "name" : "POSTGRES_HOST", "value" : module.food_oasis_prod_database.azure_host },
    { "name" : "POSTGRES_PORT", "value" : module.food_oasis_prod_database.port },
    { "name" : "POSTGRES_DATABASE", "value" : module.food_oasis_prod_database.database },
    { "name" : "POSTGRES_USERNAME", "value" : module.food_oasis_prod_database.owner_username },
    // The Azure server requires TLS. The app uses SSL unless this is "false".
    { "name" : "POSTGRES_SSL", "value" : "true" },

    { "name" : "AWS_REGION", "value" : "us-west-2" },
    { "name" : "PLACE_INDEX_NAME", "value" : aws_location_place_index.this["prod"].index_name },

    // Heroku production's values, which match staging's.
    { "name" : "EMAIL_USER", "value" : "donotreply@foodoasis.net" },
    { "name" : "CONTACT_US_LA", "value" : "foodoasis@hackforla.org" },
    { "name" : "CONTACT_US_HAWAII", "value" : "info@alohaharvest.org" },
  ]
  container_environment_secrets = [
    { "name" : "POSTGRES_PASSWORD", "keyVaultSecretId" : module.food_oasis_prod_database.owner_password_key_vault_secret_id },
    { "name" : "JWT_SECRET", "keyVaultSecretId" : module.food_oasis_prod_jwt_secret.key_vault_secret_id },
  ]

  // Runs food-oasis/fullstack:prod, deployed by deploy-to-azure.yml in hackforla/food-oasis on
  // every push to main. azure_apex gives the Web App prevent_destroy: both bare domains' A
  // records point at the plan's inbound IP.
  azure_enabled          = true
  azure_project          = module.azure
  azure_ci_principal_ids = [module.food_oasis_cicd.azure_principal_id]
  azure_sidecar_enabled  = true
  azure_apex             = true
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
