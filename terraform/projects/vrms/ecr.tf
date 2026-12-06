// Being removed: both environments run on Azure from vrms/backend and vrms/frontend in the
// Azure registry (hackforla/incubator#320). force_delete has to be in state before the change
// that removes these module calls, or the destroy fails with RepositoryNotEmptyException.
module "ecr_backend" {
   source = "../../modules/ecr"
   project_name = local.project_name
   repository_name = "vrms-backend"
   force_delete = true
} 

module "ecr_frontend" {
   source = "../../modules/ecr"
   project_name = local.project_name
   repository_name = "vrms-frontend"
   force_delete = true
} 