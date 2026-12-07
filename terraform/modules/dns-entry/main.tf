/**
 * # dns-entry
 *
 * This is used to create a root DNS entry in Route 53, for example "qa.vrms.io" or "staging.homeunite.us".
 * The Route 53 DNS entry points to incubator's main ingress (cloudfront or ALB). All services that require
 * web access (frontends or API backends) should use this.
 *
 * Set `apex = true` (and leave `subdomain` unset) for the zone's own name, for example `vrms.io`. On
 * AWS that is an alias A record to the load balancer, since an apex can't be a CNAME.
 *
 * ## Azure
 *
 * Two inputs move a hostname from the load balancer to an Azure Web App, in two steps:
 *
 * 1. `azure_enabled = true`, with `azure_web_app` set to the `container` module's `azure_web_app`
 *    output, **prepares** Azure without moving any traffic: it writes the `asuid.<hostname>` TXT
 *    record holding the app's verification ID and binds the hostname to the app. Azure accepts the
 *    binding while the hostname still points at the load balancer, because the TXT record proves
 *    ownership. Do this while the app runs on both clouds.
 * 2. `target = "azure"` is the cutover. The record points at the app instead (a CNAME to its
 *    `<name>.azurewebsites.net`, or for an apex an A record to its inbound IP), and the module issues
 *    a free App Service managed certificate and binds it with SNI. Setting `target` back to `"aws"`
 *    rolls back.
 *
 * **The cutover has a short TLS gap.** Azure only issues the managed certificate once the hostname
 * points at the app, so between the record changing and the certificate being bound, HTTPS to the
 * hostname gets App Service's own certificate, which doesn't match. HTTP is unaffected.
 *
 * Records declared directly in a project's `dns.tf` (most apexes and some `www` names) can move
 * into this module at that project's cutover. The module names records relative to the zone
 * (`qa`, not `qa.vrms.io`), and Route 53 treats the two as different names to Terraform, so the move
 * replaces the record: a `moved` block makes it delete before it creates, with a gap of about 30
 * seconds.
 */

// terraform-docs-ignore
data "aws_route53_zone" "this" {
  zone_id = var.zone_id
}

// terraform-docs-ignore
data "aws_lb" "this" {
  // Only looked up for a record that points at the load balancer, so the lookup doesn't
  // fail every plan once the load balancer is gone (hackforla/incubator#323).
  count = var.target == "aws" ? 1 : 0
  arn   = "arn:aws:elasticloadbalancing:us-west-2:035866691871:loadbalancer/app/incubator-prod-lb/7451adf77133ef36"
}

locals {
  zone_name = trimsuffix(data.aws_route53_zone.this.name, ".")
  hostname  = var.apex ? local.zone_name : "${var.subdomain}.${local.zone_name}"
  to_azure  = var.target == "azure"
}

resource "aws_route53_record" "www" {
  count = var.apex ? 0 : 1

  zone_id = var.zone_id
  name    = var.subdomain
  type    = "CNAME"
  ttl     = 300
  records = [local.to_azure ? try(var.azure_web_app.default_hostname, null) : one(data.aws_lb.this[*].dns_name)]
}

# An apex can't be a CNAME: an alias to the load balancer on AWS, an A record to the Web App's
# inbound IP on Azure. Switching between them updates the record in place.
resource "aws_route53_record" "apex" {
  count = var.apex ? 1 : 0

  zone_id = var.zone_id
  name    = local.zone_name
  type    = "A"
  ttl     = local.to_azure ? 300 : null
  records = local.to_azure ? [try(var.azure_web_app.inbound_ip_address, null)] : null

  dynamic "alias" {
    for_each = local.to_azure ? [] : [1]
    content {
      name                   = one(data.aws_lb.this[*].dns_name)
      zone_id                = one(data.aws_lb.this[*].zone_id)
      evaluate_target_health = false
    }
  }
}

# ---------------------------------------------------------------------------
# Azure
# ---------------------------------------------------------------------------

# Proves to Azure that we own the hostname, so it can be bound before it points at the app.
# Unquoted: the provider adds the quotes.
resource "aws_route53_record" "asuid" {
  count = var.azure_enabled ? 1 : 0

  zone_id = var.zone_id
  name    = var.apex ? "asuid" : "asuid.${var.subdomain}"
  type    = "TXT"
  ttl     = 300
  records = [var.azure_web_app.custom_domain_verification_id]
}

# ssl_state and thumbprint are set by the certificate binding below, a separate resource, so
# this one must not try to undo them (as the provider documents).
resource "azurerm_app_service_custom_hostname_binding" "this" {
  count = var.azure_enabled ? 1 : 0

  hostname            = local.hostname
  app_service_name    = var.azure_web_app.name
  resource_group_name = var.azure_web_app.resource_group_name

  lifecycle {
    ignore_changes = [ssl_state, thumbprint]
  }

  depends_on = [aws_route53_record.asuid]
}

# Azure only issues it once the hostname points at the app, hence the depends_on.
resource "azurerm_app_service_managed_certificate" "this" {
  count = local.to_azure ? 1 : 0

  custom_hostname_binding_id = azurerm_app_service_custom_hostname_binding.this[0].id
  tags = {
    managed-by = "terraform-incubator"
  }

  depends_on = [aws_route53_record.www, aws_route53_record.apex]
}

resource "azurerm_app_service_certificate_binding" "this" {
  count = local.to_azure ? 1 : 0

  hostname_binding_id = azurerm_app_service_custom_hostname_binding.this[0].id
  certificate_id      = azurerm_app_service_managed_certificate.this[0].id
  ssl_state           = "SniEnabled"
}
