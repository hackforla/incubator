module "cicd" {
    source = "../../modules/cicd_integration"
    project_name = local.project_name
    repository_name = "VRMS"

    // Azure CI identity for the deploy-to-azure workflows (hackforla/incubator#320). The AWS
    // role, incubator-cicd-vrms, was removed after the cutover.
    aws_enabled               = false
    azure_enabled             = true
    repository_id             = "226157870" // gh api repos/hackforla/VRMS --jq .id
    azure_resource_group_name = module.azure.resource_group_name
    azure_location            = module.azure.location
}