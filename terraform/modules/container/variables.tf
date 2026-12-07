variable "project_name" {
  description = "HfLA project name (vrms, home-unite-us, civic-tech-index, etc). This is what the `project` tag carries, so it must be the project name from the tag standard -- never an application, environment or repository name."
}

variable "environment" {
  type = string
}

variable "application_type" {
  type        = string
  description = "defines what type of application is running, fullstack, frontend, backend, etc. Part of the Web App's and the registry repository's names."
}

variable "container_port" {
  type        = number
  description = "The port the application listens on inside the container."
}

variable "container_environment" {
  description = "a list of name/value pairs of environmental variables. example: `{name = 'environment', value = 'production'}`"
  type = list(object({
    name  = string
    value = string
  }))
}

variable "container_environment_secrets" {
  description = "Like `container_environment`, but each value is a Key Vault reference. Database credentials and such should use this. Example: `{name = 'postgresql_password', keyVaultSecretId = (KEY VAULT SECRET ID)}`, where the id is the `secret` module's `key_vault_secret_id` output."
  type = list(object({
    name             = string
    keyVaultSecretId = string
  }))
  default = []
}

variable "health_check_path" {
  description = "Path App Service's health check requests. It should return HTTP 200 while the app is up."
  type        = string
  default     = "/"
}

variable "azure_project" {
  description = "The project's `azure-project` module, passed whole (e.g. `azure_project = module.azure`)."
  type = object({
    resource_group_id     = string
    resource_group_name   = string
    location              = string
    identity_id           = string
    identity_client_id    = string
    identity_principal_id = string
  })
}

variable "azure_image_tag" {
  description = "Tag of `<project>/<application_type>` in the registry for the Web App to run. Defaults to the environment name, which the deploy workflow pushes; set a commit tag to pin one."
  type        = string
  default     = null
}

variable "azure_container_environment" {
  description = "More environment variables, overriding `container_environment` entries of the same name. Left from the migration, when values differed between the clouds."
  type = list(object({
    name  = string
    value = string
  }))
  default = []
}

variable "azure_ci_principal_ids" {
  description = "Principal IDs granted Website Contributor on the Web App, so a deploy workflow can restart it: normally `[module.<project>_cicd.azure_principal_id]`."
  type        = list(string)
  default     = []
}

variable "azure_sidecar_enabled" {
  description = "Run the Azure-to-AWS credential sidecar beside the app, so the app's AWS SDK gets credentials for this container's task role."
  type        = bool
  default     = false
}

variable "azure_sidecar_image_tag" {
  description = "Tag of `utilities/azure-aws-oidc-sidecar` in the registry: a commit SHA, since the sidecar has no `latest` tag."
  type        = string
  default     = "fd8d0e1"
}

variable "azure_apex" {
  description = "Set for a Web App that serves an apex domain. It is then created with `prevent_destroy`; see \"Apex domains\" above."
  type        = bool
  default     = false
}

variable "azure_log_retention_days" {
  description = "Days the Web App keeps container logs."
  type        = number
  default     = 7
}
