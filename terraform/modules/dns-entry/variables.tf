variable "zone_id" {
  type        = string
  description = "the Route 53 hosted zone id to create the entry"
}

variable "subdomain" {
  type        = string
  default     = null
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

variable "azure_web_app" {
  type = object({
    id                            = string
    name                          = string
    resource_group_name           = string
    default_hostname              = string
    custom_domain_verification_id = string
    inbound_ip_address            = string
  })
  description = "The Web App to point the hostname at and bind it to: the `container` module's `azure_web_app` output."
}
