// The ECS image repository, empty of users since hackforla/incubator#322 moved Food Oasis to
// Azure. force_delete lets the next change remove it although it still holds images; it is a
// provider-only setting that must be in state before the repository can be destroyed.
module "food_oasis_ecr_fullstack" {
  source          = "../../modules/ecr"
  project_name    = local.project_name_food_oasis
  repository_name = "food-oasis-fullstack"
  force_delete    = true
}

module "food_oasis_cicd" {
  source          = "../../modules/cicd_integration"
  project_name    = local.project_name_food_oasis
  repository_name = "food-oasis"

  // Azure CI identity for deploy-to-azure.yml (hackforla/incubator#322). The AWS role,
  // incubator-cicd-food-oasis, was removed after the cutover.
  aws_enabled               = false
  azure_enabled             = true
  repository_id             = "215666884" // gh api repos/hackforla/food-oasis --jq .id
  azure_resource_group_name = module.azure.resource_group_name
  azure_location            = module.azure.location
}
