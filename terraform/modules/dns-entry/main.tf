/**
 * # dns-entry
 *
 * Points a hostname in a Route 53 zone at an Azure Web App, for example `qa.vrms.io` or
 * `homeunite.us`, and gives it a managed certificate. Every service that needs web access uses
 * this, with `azure_web_app` set to the `container` module's `azure_web_app` output.
 *
 * The module:
 *
 * 1. Writes the record: a CNAME to the app's `<name>.azurewebsites.net` for a subdomain, or, with
 *    `apex = true` (and `subdomain` unset), an A record to the app's inbound IP for the zone's own
 *    name, since an apex can't be a CNAME. The inbound IP is the shared App Service plan's.
 * 2. Writes the `asuid.<hostname>` TXT record holding the app's verification ID, which proves to
 *    Azure that we own the hostname, and binds the hostname to the app.
 * 3. Issues a free App Service managed certificate for the hostname and binds it with SNI.
 *
 * **A new hostname has a short TLS gap.** Azure only issues the managed certificate once the
 * hostname points at the app, so until the certificate is bound, HTTPS to the hostname gets App
 * Service's own certificate, which doesn't match. Measured at about 4 minutes. HTTP is unaffected.
 *
 * **Three managed certificates on one Web App in a single apply have failed** with
 * `409 ConflictingConcurrentWriteNotAllowed` (hackforla/incubator#321); two at a time have not.
 * Add hostnames to an app two at a time.
 *
 * Until hackforla/incubator#323 the module could also point a record at the AWS load balancer,
 * with a `target` input that moved hostnames between the clouds one at a time during the Azure
 * migration (hackforla/incubator#305). The load balancer is gone, so that input went with it.
 *
 * Records declared directly in a project's `dns.tf` can move into this module with a `moved`
 * block. The module names records relative to the zone (`qa`, not `qa.vrms.io`), and the provider
 * treats the two as different names, so the move replaces the record: the `moved` block makes it
 * delete before it creates, with a gap of about 30 seconds. An apex keeps the zone's own name, so
 * it moves with no change.
 */

// terraform-docs-ignore
data "aws_route53_zone" "this" {
  zone_id = var.zone_id
}

locals {
  zone_name = trimsuffix(data.aws_route53_zone.this.name, ".")
  hostname  = var.apex ? local.zone_name : "${var.subdomain}.${local.zone_name}"
}

resource "aws_route53_record" "www" {
  count = var.apex ? 0 : 1

  zone_id = var.zone_id
  name    = var.subdomain
  type    = "CNAME"
  ttl     = 300
  records = [var.azure_web_app.default_hostname]
}

# An apex can't be a CNAME, so it is an A record to the Web App's inbound IP.
resource "aws_route53_record" "apex" {
  count = var.apex ? 1 : 0

  zone_id = var.zone_id
  name    = local.zone_name
  type    = "A"
  ttl     = 300
  records = [var.azure_web_app.inbound_ip_address]
}

# Proves to Azure that we own the hostname, so it can be bound to the app.
# Unquoted: the provider adds the quotes.
resource "aws_route53_record" "asuid" {
  zone_id = var.zone_id
  name    = var.apex ? "asuid" : "asuid.${var.subdomain}"
  type    = "TXT"
  ttl     = 300
  records = [var.azure_web_app.custom_domain_verification_id]
}

# ssl_state and thumbprint are set by the certificate binding below, a separate resource, so
# this one must not try to undo them (as the provider documents).
resource "azurerm_app_service_custom_hostname_binding" "this" {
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
  custom_hostname_binding_id = azurerm_app_service_custom_hostname_binding.this.id
  tags = {
    managed-by = "terraform-incubator"
  }

  depends_on = [aws_route53_record.www, aws_route53_record.apex]
}

resource "azurerm_app_service_certificate_binding" "this" {
  hostname_binding_id = azurerm_app_service_custom_hostname_binding.this.id
  certificate_id      = azurerm_app_service_managed_certificate.this.id
  ssl_state           = "SniEnabled"
}
