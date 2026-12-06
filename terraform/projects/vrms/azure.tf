// The project's Azure base: resource group, app identity and Key Vault (hfla-vrms).
// See hackforla/incubator#320.
module "azure" {
  source       = "../../modules/azure-project"
  project_name = local.project_name
}
