// The project's Azure base: resource group, app identity and Key Vault (hfla-food-oasis).
// See hackforla/incubator#322.
module "azure" {
  source       = "../../modules/azure-project"
  project_name = local.project_name_food_oasis
}
