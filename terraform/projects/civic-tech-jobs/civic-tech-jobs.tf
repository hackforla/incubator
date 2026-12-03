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
