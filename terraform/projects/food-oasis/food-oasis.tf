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
