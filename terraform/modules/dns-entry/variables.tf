variable "zone_id" {
  type = string
  description = "the Route 53 hosted zone id to create the entry"
}


variable "subdomain" {
    type = string
    default = null
    description = "DNS entry - for example, in `qa.vrms.io` the subdomain is `qa`. Leave unset with `apex = true`."

    validation {
      condition     = var.apex ? var.subdomain == null : var.subdomain != null
      error_message = "Set subdomain, or set apex = true and leave subdomain unset."
    }
}

variable "apex" {
  type        = bool
  default     = false
  description = "Create the record at the zone's own name, for example `vrms.io`, instead of a subdomain."
}

variable "azure_enabled" {
  type        = bool
  default     = false
  description = "Prepare the hostname for an Azure Web App: write its `asuid` TXT record and bind it to the app. Moves no traffic. Needs `azure_web_app`."

  validation {
    condition     = !var.azure_enabled || var.azure_web_app != null
    error_message = "azure_enabled needs azure_web_app."
  }
}

variable "target" {
  type        = string
  default     = "aws"
  description = "Where the record points: `aws` (the load balancer) or `azure` (the Web App, with a managed certificate). `azure` needs `azure_enabled`."

  validation {
    condition     = contains(["aws", "azure"], var.target)
    error_message = "target must be \"aws\" or \"azure\"."
  }

  validation {
    condition     = var.target == "aws" || var.azure_enabled
    error_message = "target = \"azure\" needs azure_enabled = true."
  }
}

variable "azure_web_app" {
  type = object({
    id                            = string
    name                          = string
    resource_group_name           = string
    default_hostname              = string
    custom_domain_verification_id = string
    inbound_ip_address            = string
  })
  default     = null
  description = "The Web App to bind the hostname to: the `container` module's `azure_web_app` output. Only used with `azure_enabled`."
}
