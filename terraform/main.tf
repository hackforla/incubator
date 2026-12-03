// The shared platform every project module below runs on. Adopted in hackforla/incubator#184;
// nothing consumes its outputs yet.
module "platform" {
    source = "./platform"
}

// hackforla/devops-security's IAM OIDC provider for the Entra tenant lists this as its
// client ID (hackforla/devops-security#236).
output "azure_aws_credential_audience_client_id" {
  description = "Client ID of the Entra app registration Azure apps request as the audience when exchanging their identity for AWS credentials."
  value       = module.platform.azure_aws_credential_audience_client_id
}

module "people-depot" {
    source = "./projects/people-depot"

    providers = {
        postgresql       = postgresql
        postgresql.azure = postgresql.azure
    }

    // peopledepot-dev.vrms.io sits in a zone the vrms project owns.
    vrms_zone_id = module.vrms.zone_id

    shared_user_pool_id  = aws_cognito_user_pool.shared.id
    shared_user_pool_arn = aws_cognito_user_pool.shared.arn
}

module "civic-tech-jobs" {
    source = "./projects/civic-tech-jobs"

    providers = {
        postgresql       = postgresql
        postgresql.azure = postgresql.azure
    }
}

module "home-unite-us" {
    source = "./projects/home-unite-us"

    providers = {
        postgresql       = postgresql
        postgresql.azure = postgresql.azure
    }
}

module "vrms" {
    source = "./projects/vrms"

    shared_user_pool_id  = aws_cognito_user_pool.shared.id
    shared_user_pool_arn = aws_cognito_user_pool.shared.arn
}

module "civic-tech-index" {
    source = "./projects/civic-tech-index"

    providers = {
        postgresql       = postgresql
        postgresql.azure = postgresql.azure
    }
}

module "ballotnav" {
    source = "./projects/ballotnav"
}

module "three-eleven-data" {
    source = "./projects/311-data"
}

module "access-the-data" {
    source = "./projects/access-the-data"
}

module "food-oasis" {
    source = "./projects/food-oasis"

    providers = {
        postgresql       = postgresql
        postgresql.azure = postgresql.azure
    }
}




data "aws_caller_identity" "current" {}
