// project name, used across all envs
locals {
    project_name_people_depot = "people-depot"
}


module "people_depot_cicd" {
    source = "../../modules/cicd_integration"
    project_name = local.project_name_people_depot
    repository_name = "peopledepot"

    // Azure CI identity for deploy-to-azure.yml (hackforla/incubator#319). The AWS role,
    // incubator-cicd-people-depot, was removed after the cutover.
    repository_id             = "429264142" // gh api repos/hackforla/peopledepot --jq .id
    azure_resource_group_name = module.azure.resource_group_name
    azure_location            = module.azure.location
}

// The project's Azure base: resource group, app identity and Key Vault (hfla-people-depot).
module "azure" {
  source       = "../../modules/azure-project"
  project_name = local.project_name_people_depot

  role_assignments = {
    // People Depot developers can read the dev Web App's logs (log stream and log files),
    // which needs Website Contributor; Reader can't open them. It also lets them restart,
    // configure and deploy to People Depot's apps, and nothing outside this resource group.
    // The group and its members live in hackforla/devops-security
    // (terraform/azure-users.tf, hackforla/devops-security#249). Hard-coded because
    // incubator's CI identities can't read Entra groups: if the group is ever recreated,
    // update this ID.
    developers = {
      principal_id         = "7879da49-250e-452d-bcfa-60313cf36f23" // azure-people-depot-developers
      role_definition_name = "Website Contributor"
      principal_type       = "Group"
    }
  }
}