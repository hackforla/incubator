// project name, used across all envs
locals {
    project_name_people_depot = "people-depot"
}

// Being removed: dev runs on Azure from people-depot/backend in the Azure registry
// (hackforla/incubator#319). force_delete has to be in state before the change that removes
// this module call, or the destroy fails with RepositoryNotEmptyException.
module "people_depot_ecr_backend" {
   source = "../../modules/ecr"
   project_name = local.project_name_people_depot
   repository_name = "people-depot-backend"
   force_delete = true
}

module "people_depot_cicd" {
    source = "../../modules/cicd_integration"
    project_name = local.project_name_people_depot
    repository_name = "peopledepot"

    // Azure CI identity for deploy-to-azure.yml (hackforla/incubator#319). The AWS role,
    // incubator-cicd-people-depot, was removed after the cutover.
    aws_enabled               = false
    azure_enabled             = true
    repository_id             = "429264142" // gh api repos/hackforla/peopledepot --jq .id
    azure_resource_group_name = module.azure.resource_group_name
    azure_location            = module.azure.location
}

// The project's Azure base: resource group, app identity and Key Vault (hfla-people-depot).
module "azure" {
  source       = "../../modules/azure-project"
  project_name = local.project_name_people_depot
}