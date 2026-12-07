module "ecr_fullstack" {
   source = "../../modules/ecr"
   project_name = local.project_name
   repository_name = "home-unite-us-fullstack"

   // Allows the repository to be destroyed with its images, in the follow-up change that removes it.
   // Home Unite Us's images are in the Azure registry since hackforla/incubator#321.
   force_delete = true
}

// The production image repository, adopted as a plain resource rather than through
// modules/ecr. That module derives the repository name from the project name, which
// would make this `home-unite-us`; the repository predates that convention and its
// name is referenced by the running production task definition and by the project's
// own CI, so it cannot be renamed without breaking both. See hackforla/incubator#166.
resource "aws_ecr_repository" "homeuniteus_prod" {
  name                 = "homeuniteus"
  image_tag_mutability = "MUTABLE"

  // Allows the repository to be destroyed with its images, in the follow-up change that removes it.
  // Prod's image is in the Azure registry since hackforla/incubator#321, under the same tag.
  force_delete = true
  tags = {
    project = local.project_name
  }

  image_scanning_configuration {
    scan_on_push = true
  }
}
