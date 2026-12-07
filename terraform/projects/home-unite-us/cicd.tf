
module "cicd_integration" {
    source = "../../modules/cicd_integration"
    project_name = local.project_name
    repository_name = "HomeUniteUs"

    // Azure CI identity for deploy-to-azure.yml (hackforla/incubator#321). The AWS role,
    // incubator-cicd-home-unite-us, was removed after the cutover.
    aws_enabled               = false
    azure_enabled             = true
    repository_id             = "228981080" // gh api repos/hackforla/HomeUniteUs --jq .id
    azure_resource_group_name = module.azure.resource_group_name
    azure_location            = module.azure.location
}
