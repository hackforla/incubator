
// Being removed: stage runs on Azure from civic-tech-jobs/fullstack in the Azure registry
// (hackforla/incubator#318). force_delete has to be in state before the change that removes
// this module call, or the destroy fails with RepositoryNotEmptyException.
module "civic_tech_jobs_ecr_fullstack" {
   source = "../../modules/ecr"
   project_name = local.project_name_civic_tech_jobs
   repository_name = "civic-tech-jobs-fullstack"
   force_delete = true
}

module "civic_tech_jobs_cicd" {
    source = "../../modules/cicd_integration"
    project_name = local.project_name_civic_tech_jobs
    repository_name = "CivicTechJobs"

    // Azure CI identity for deploy-to-azure.yml (hackforla/incubator#318). The AWS role,
    // incubator-cicd-civic-tech-jobs, was removed after the cutover.
    aws_enabled               = false
    azure_enabled             = true
    repository_id             = "297491982" // gh api repos/hackforla/CivicTechJobs --jq .id
    azure_resource_group_name = module.azure.resource_group_name
    azure_location            = module.azure.location
}

// The project's Azure base: resource group, app identity and Key Vault (hfla-civic-tech-jobs).
module "azure" {
  source       = "../../modules/azure-project"
  project_name = local.project_name_civic_tech_jobs
}
