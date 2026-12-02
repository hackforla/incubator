variable "project_name" {
  description = "HfLA project name (vrms, home-unite-us, civic-tech-index, etc). This is what the `project` tag carries, so it must be the project name from the tag standard -- never an application, environment or repository name."
}

variable "environment" {
  type = string
}

variable "application_type" {
  type        = string
  description = "defines what type of application is running, fullstack, client, backend, etc. will be used for cloudwatch logs"
}

variable "container_image" {
  description = "The full address of the ECR image used by the container: for example `035866691871.dkr.ecr.us-west-2.amazonaws.com/civic-tech-index-backend:77845e0`. Required when `aws_enabled`; the Azure image is set by `azure_image_tag`."
  type = string
  default = null

  validation {
    condition     = !var.aws_enabled || var.container_image != null
    error_message = "container_image is required when aws_enabled is true."
  }
}

variable "container_cpu" {
  type    = number
  description = "CPU allocation for the container. 1024 is a full vCPU. Typically containers can run on much less"
  default = 256
}

variable "container_memory" {
  type    = number
  description = "memory allocation in MB. 1024 is one full gig of memory"
  default = 1024
}

variable "container_port" {
  type    = number
  description = "what port this container opens up to the outside"
}

variable "container_environment" {
  description = "a list of name/value pairs of environmental variables. example: `{name = 'environment', value = 'production'}`"
  type = list(object({
    name = string
    value = string
  }))
}

variable "container_environment_secrets" {
  description = "similar to `container_environment`, but values are set from secrets. Database credentails and such should use this. example: `{name = 'postgresql_password', valueFrom = (SECRET_ARN), keyVaultSecretId = (KEY VAULT SECRET ID)}`. With the `secret` module, `valueFrom` is its `arn` output (needed when `aws_enabled`) and `keyVaultSecretId` its `key_vault_secret_id` output (needed when `azure_enabled`)."
  type = list(object({
    name             = string
    valueFrom        = optional(string)
    keyVaultSecretId = optional(string)
  }))

  default = []

  validation {
    condition     = !var.aws_enabled || alltrue([for s in var.container_environment_secrets : s.valueFrom != null])
    error_message = "Every secret needs valueFrom when aws_enabled is true."
  }

  validation {
    condition     = !var.azure_enabled || alltrue([for s in var.container_environment_secrets : s.keyVaultSecretId != null])
    error_message = "Every secret needs keyVaultSecretId when azure_enabled is true."
  }
}

variable listener_priority {
  description = "rule priority for load balancer rules. Make sure that rules with a longer path, `/api/v1/*` have a LOWER priority (evaluated first) than shorter ones, `/*`. Required when `aws_enabled`."
  type = number
  default = null

  validation {
    condition     = !var.aws_enabled || var.listener_priority != null
    error_message = "listener_priority is required when aws_enabled is true."
  }
}

variable "hostname" {
    description = "hostname for load balancer routing, ex: \"www.vrms.io\". Required when `aws_enabled`."
    type = string
    default = null

    validation {
      condition     = !var.aws_enabled || var.hostname != null
      error_message = "hostname is required when aws_enabled is true."
    }
}

variable "path" {
    description = "path for load balancer routing, for example `/api/*`"
    type = string
    default = null
}

variable "health_check_path" {
    description = "path for load balancer health checks. This path should return HTTP 200 if the app is up. This path does not need to follow the prefix of `path`, it can be any path"
    type = string
    default = "/"
}

variable "health_check_matcher" {
    description = "HTTP codes the load balancer health check accepts as healthy, comma-separated or as a range, for example `200-299`"
    type = string
    default = "200,400,404"
}

variable "additional_host_urls" {
    type = list(string)
    description = "if multiple hostnames route to this container. For example, both `www.vrms.io` and `vrms.io`"
    default = []
}

variable "launch_type" {
  description = "infrastructure type, either `ec2` or `fargate`. Always use `ec2` unless you have a good reason"
  type = string
  default = "fargate"

  validation {
    condition     = contains(["ec2", "fargate"], var.launch_type)
    error_message = "Must be either \"ec2\" or \"fargate\"."
  }
}

variable "network_mode" {
  description = "Task networking, either `awsvpc` (the default) or `bridge`. `bridge` shares the host's interface and uses no ENI, which is how many services fit on one small instance; see \"Network modes\" at the top of this page. Fargate supports only `awsvpc`."
  type        = string
  default     = "awsvpc"

  validation {
    condition     = contains(["awsvpc", "bridge"], var.network_mode)
    error_message = "Must be either \"awsvpc\" or \"bridge\"."
  }

  # launch_type defaults to "fargate", so this also catches a caller who sets bridge but
  # forgets launch_type = "ec2".
  validation {
    condition     = !(var.network_mode == "bridge" && var.launch_type == "fargate")
    error_message = "Fargate supports only awsvpc. Set launch_type = \"ec2\" to use bridge."
  }
}

variable "deployment_minimum_healthy_percent" {
  description = "Percent of the desired count that must stay running during a deploy. Leave null to derive from `environment`: 100 for prod, 0 everywhere else."
  type        = number
  default     = null
}

variable "deployment_maximum_percent" {
  description = "Ceiling on running tasks during a deploy. Defaults to 200, which lets a deploy start the new task before stopping the old one."
  type        = number
  default     = null
}

variable "container_memory_reservation" {
  description = "Soft memory limit in MiB. ECS subtracts this from a container instance when placing the task; the container may burst above it up to `container_memory`, which stays the hard cap. EC2 launch type only."
  type        = number
  default     = 256
}

variable "use_own_execution_role" {
  description = "`true` (the default) runs the task under this container's own project-scoped execution role. `false` falls back to the shared `incubator-prod-ecs-task-role`, which is to be deleted once nothing uses it; this variable goes with it. See hackforla/incubator#201."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# Azure. See "Azure" in main.tf's header.
# ---------------------------------------------------------------------------

variable "aws_enabled" {
  description = "Run the container on ECS. Turning it off destroys the ECS service, task definition, target group, listener rule, log group and execution role."
  type        = bool
  default     = true
}

variable "azure_enabled" {
  description = "Run the container as an Azure Web App. Needs `azure_project`, and the image already in the registry."
  type        = bool
  default     = false

  validation {
    condition     = !var.azure_enabled || var.azure_project != null
    error_message = "azure_enabled needs azure_project."
  }
}

variable "azure_project" {
  description = "The project's `azure-project` module, passed whole (e.g. `azure_project = module.azure_project`). Only used with `azure_enabled`."
  type = object({
    resource_group_id     = string
    resource_group_name   = string
    location              = string
    identity_id           = string
    identity_client_id    = string
    identity_principal_id = string
  })
  default = null
}

variable "azure_image_tag" {
  description = "Tag of `<project>/<application_type>` in the registry for the Web App to run. Defaults to the environment name, which the deploy workflow pushes; set a commit tag to pin one."
  type        = string
  default     = null
}

variable "azure_container_environment" {
  description = "Environment variables for the Web App only, overriding `container_environment` entries of the same name. For values that differ between the clouds, such as a database host."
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
