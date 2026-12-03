# One repository per application codebase, shared by every environment, as vrms-backend
# and people-depot-backend are. repository_name is still needed: without it the module
# would name the repository after the project alone.
#
# Being removed: both environments run on Azure from civic-tech-index/backend:77845e0 in the
# Azure registry, the same digest as the one image here (hackforla/incubator#317). force_delete
# has to be in state before the change that removes this module call, or the destroy fails with
# RepositoryNotEmptyException.
module "ecr_backend" {
  source          = "../../modules/ecr"
  project_name    = local.project_name
  repository_name = "civic-tech-index-backend"
  force_delete    = true
}
