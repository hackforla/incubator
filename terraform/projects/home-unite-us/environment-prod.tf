// Production for home-unite-us.
//
// This stands the production stack up ALONGSIDE the existing unmanaged `homeuniteus`
// service rather than replacing it. Its listener rule sits at priority 17 and the live
// one at 16; the load balancer evaluates the lower number first, so nothing here takes
// traffic until rule 16 is removed. That cutover, and deleting the old stack, is a
// separate change. See hackforla/incubator#166.

module "prod_service" {
  source           = "../../modules/container"
  project_name     = local.project_name
  environment      = "prod"
  application_type = "fullstack"

  launch_type  = "ec2"
  network_mode = "bridge"

  container_port = 80

  // Sized to match what the unmanaged service runs today.
  container_cpu                = 256
  container_memory             = 512
  container_memory_reservation = 512

  // The tag production is already serving. It is date-and-SHA stamped rather than a
  // moving tag like `:qa`, so it cannot drift the way the mutable tags elsewhere in
  // this account have. Building a fresh production image is being handled separately
  // with the HomeUniteUs team.
  container_image = "${aws_ecr_repository.homeuniteus_prod.repository_url}:2dc864ae50.20250220-172003"

  // Every value the application needs is set here explicitly. The image carries a
  // baked-in .env file with the same keys; environment variables take precedence over
  // it, so declaring the full set is what stops production depending on a file nobody
  // can read. These point at the production Cognito pool imported in cognito-prod.tf,
  // NOT the QA pool in cognito-qa.tf.
  container_environment = [
    // The image is built with HUU_TARGET_ENV=qa, which bakes /var/www/qa.homeunite.us
    // and /var/log/qa.homeunite.us into it, so this must stay "qa" while that tag is
    // in use. It is not a copy-paste error from the QA environment.
    { "name" : "HUU_ENVIRONMENT", "value" : "qa" },
    { "name" : "APP_ENVIRONMENT", "value" : "DEV" },
    // Matches what the unmanaged service runs. Reducing it to INFO was considered and
    // deliberately not done, to keep this migration behaviour-preserving.
    { "name" : "LOG_LEVEL", "value" : "DEBUG" },
    // SQLite on the container's own filesystem, which is what production has always
    // run on -- the RDS instance is not involved despite what the abandoned Terragrunt
    // state suggests. The task definition declares no volume and no mount, so this file
    // is created empty on every task start and destroyed with the task. Application
    // data therefore does not survive a deploy or a host drain; the
    // log group shows 743 task generations. Reproduced here deliberately so the cutover
    // changes nothing, and recorded so the next reader does not mistake it for working
    // persistence. The absolute form is used because a relative URL would depend on the
    // process's working directory.
    { "name" : "DATABASE_URL", "value" : "sqlite:////opt/huu/homeuniteus.db" },
    { "name" : "COGNITO_CLIENT_ID", "value" : aws_cognito_user_pool_client.homeuniteus_prod.id },
    { "name" : "COGNITO_CLIENT_SECRET", "value" : aws_cognito_user_pool_client.homeuniteus_prod.client_secret },
    { "name" : "COGNITO_REGION", "value" : "us-west-2" },
    { "name" : "COGNITO_REDIRECT_URI", "value" : "https://qa.homeunite.us/signin" },
    { "name" : "COGNITO_USER_POOL_ID", "value" : aws_cognito_user_pool.homeuniteus_prod.id },
    { "name" : "COGNITO_ENDPOINT_URL", "value" : "https://homeuniteus.auth.us-west-2.amazoncognito.com" },
    // Left empty deliberately so boto3 falls back to the task role below, rather than
    // the static access key of the homeuniteus-app IAM user that the baked .env uses.
    // Retiring that user and its key is part of the cleanup change.
    { "name" : "COGNITO_ACCESS_ID", "value" : "" },
    { "name" : "COGNITO_ACCESS_KEY", "value" : "" },
    // The frontend bundle is compiled with VITE_HUU_API_BASE_URL=https://qa.homeunite.us/api,
    // so the backend's ROOT_URL has to agree with it or the OAuth redirect breaks.
    { "name" : "ROOT_URL", "value" : "https://qa.homeunite.us" }
  ]

  // All three hostnames are served by this one rule. www is the public name; qa is what
  // the image's baked URLs point at, so the auth flow needs it until a rebuilt image
  // moves them to www. The apex was added in hackforla/incubator#183: it had pointed at
  // a dead Terragrunt-era address for years, and repointing it at the load balancer
  // without listing it here would have left it hitting the listener's default redirect
  // to www.hackforla.org rather than reaching this service.
  hostname             = "qa.homeunite.us"
  additional_host_urls = ["www.homeunite.us", "homeunite.us"]
  path                 = "/*"

  // Checks the API rather than "/". The container runs nginx in the foreground and the
  // API as a background process, so nginx keeps serving the static bundle -- and the
  // target keeps reporting healthy -- even when the API is dead. That happened on the
  // first deploy of this service and a "/" check reported it healthy throughout.
  health_check_path = "/api/health/"

  listener_priority = 17

  // Azure (hackforla/incubator#321). Runs home-unite-us/fullstack:prod, copied from ECR with the
  // image ECS runs (2dc864ae50.20250220-172003, same digest); later deploys come from
  // deploy-to-azure.yml in hackforla/HomeUniteUs, which this CI identity may restart. SQLite stays
  // inside the container, as on ECS, so it is reset whenever the app restarts. The sidecar gives
  // boto3 this container's task role, which carries AmazonCognitoPowerUser (below). azure_apex gives
  // the Web App prevent_destroy: homeunite.us's A record will point at the plan's inbound IP.
  azure_enabled          = true
  azure_project          = module.azure
  azure_ci_principal_ids = [module.cicd_integration.azure_principal_id]
  azure_sidecar_enabled  = true
  azure_apex             = true
  azure_container_environment = [
    // boto3 reads its region only from AWS_DEFAULT_REGION, which ECS sets and App Service doesn't.
    // See the same setting in environment-qa.tf.
    { "name" : "AWS_DEFAULT_REGION", "value" : "us-west-2" },
  ]
}

resource "aws_iam_role_policy_attachment" "prod_cognito" {
  role       = module.prod_service.task_role_name
  policy_arn = "arn:aws:iam::aws:policy/AmazonCognitoPowerUser"
}

// homeunite.us, www.homeunite.us and qa.homeunite.us, moved here from dns.tf for the move to Azure
// (hackforla/incubator#321). All three are production; qa is the name the image's Cognito redirect
// and ROOT_URL use, and it keeps pointing at prod (decided 2026-12-06). azure_enabled binds each
// hostname to the prod Web App; target = "azure" is the cutover, at which the apex becomes an A
// record to the Web App's inbound IP.
module "prod_apex_dns" {
  source        = "../../modules/dns-entry"
  zone_id       = aws_route53_zone.this.zone_id
  apex          = true
  azure_enabled = true
  azure_web_app = module.prod_service.azure_web_app
  target        = "aws"
}

module "prod_www_dns" {
  source        = "../../modules/dns-entry"
  zone_id       = aws_route53_zone.this.zone_id
  subdomain     = "www"
  azure_enabled = true
  azure_web_app = module.prod_service.azure_web_app
  target        = "aws"
}

module "prod_qa_dns" {
  source        = "../../modules/dns-entry"
  zone_id       = aws_route53_zone.this.zone_id
  subdomain     = "qa"
  azure_enabled = true
  azure_web_app = module.prod_service.azure_web_app
  target        = "aws"
}

// The apex keeps its name in the module ("homeunite.us"), so it moves without replacement. www's and
// qa's names become "www" and "qa" rather than the full names, which Terraform treats as a
// replacement: these blocks make each delete before create. No [0]: dns-entry's own moved block
// carries them on to www[0].
moved {
  from = aws_route53_record.apex
  to   = module.prod_apex_dns.aws_route53_record.apex[0]
}

moved {
  from = aws_route53_record.www
  to   = module.prod_www_dns.aws_route53_record.www
}

moved {
  from = aws_route53_record.qa
  to   = module.prod_qa_dns.aws_route53_record.www
}
