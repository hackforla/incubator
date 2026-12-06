variable "project_name" {
  type        = string
  description = "HfLA project name (vrms, home-unite-us, etc). Names the Web App `hfla-<project>-router-<environment>`."
}

variable "environment" {
  type        = string
  description = "The environment this router serves, e.g. dev or prod."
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

variable "routes" {
  description = "Path prefixes and the Web App hostname each goes to, e.g. `[{ path = \"/api/\", upstream_host = module.backend.azure_default_hostname }, { path = \"/\", upstream_host = module.frontend.azure_default_hostname }]`. Matched as nginx prefix locations: the longest matching prefix wins, so order doesn't matter. Include `/` to catch everything else."
  type = list(object({
    path          = string
    upstream_host = string
  }))

  validation {
    condition     = alltrue([for r in var.routes : startswith(r.path, "/")])
    error_message = "Every route's path must start with /."
  }

  validation {
    condition     = length(distinct([for r in var.routes : r.path])) == length(var.routes)
    error_message = "Route paths must be unique."
  }
}

variable "image_tag" {
  type        = string
  description = "Tag of `utilities/nginx-router` in the shared registry, the short commit SHA `build-nginx-router.yml` pushed."
}

variable "health_check_path" {
  type        = string
  default     = "/router-health"
  description = "Path the router answers itself, used as App Service's health check. Pick one no upstream needs."
}

variable "apex" {
  type        = bool
  default     = false
  description = "Set for a router that serves an apex domain: the app then carries `prevent_destroy`, because recreating it could change the inbound IP the apex's A record points at. Changing this on an existing router needs a one-off `moved` block."
}

variable "log_retention_days" {
  type        = number
  default     = 7
  description = "Days to keep the router's logs on the app's file system."
}
