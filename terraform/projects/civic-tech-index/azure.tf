// The project's Azure base: resource group, app identity and Key Vault (hfla-civic-tech-index).
// Civic Tech Index is the pilot for the move to Azure, hackforla/incubator#316.
module "azure" {
  source       = "../../modules/azure-project"
  project_name = local.project_name
}
