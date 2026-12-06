// The project's Azure base: resource group, app identity and Key Vault (hfla-home-unite-us).
// See hackforla/incubator#321.
module "azure" {
  source       = "../../modules/azure-project"
  project_name = local.project_name
}
