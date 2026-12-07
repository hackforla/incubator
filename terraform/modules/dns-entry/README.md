<!-- BEGIN_TF_DOCS -->
# dns-entry

Points a hostname in a Route 53 zone at an Azure Web App, for example `qa.vrms.io` or
`homeunite.us`, and gives it a managed certificate. Every service that needs web access uses
this, with `azure_web_app` set to the `container` module's `azure_web_app` output.

The module:

1. Writes the record: a CNAME to the app's `<name>.azurewebsites.net` for a subdomain, or, with
   `apex = true` (and `subdomain` unset), an A record to the app's inbound IP for the zone's own
   name, since an apex can't be a CNAME. The inbound IP is the shared App Service plan's.
2. Writes the `asuid.<hostname>` TXT record holding the app's verification ID, which proves to
   Azure that we own the hostname, and binds the hostname to the app.
3. Issues a free App Service managed certificate for the hostname and binds it with SNI.

**A new hostname has a short TLS gap.** Azure only issues the managed certificate once the
hostname points at the app, so until the certificate is bound, HTTPS to the hostname gets App
Service's own certificate, which doesn't match. Measured at about 4 minutes. HTTP is unaffected.

**Three managed certificates on one Web App in a single apply have failed** with
`409 ConflictingConcurrentWriteNotAllowed` (hackforla/incubator#321); two at a time have not.
Add hostnames to an app two at a time.

Until hackforla/incubator#323 the module could also point a record at the AWS load balancer,
with a `target` input that moved hostnames between the clouds one at a time during the Azure
migration (hackforla/incubator#305). The load balancer is gone, so that input went with it.

Records declared directly in a project's `dns.tf` can move into this module with a `moved`
block. The module names records relative to the zone (`qa`, not `qa.vrms.io`), and the provider
treats the two as different names, so the move replaces the record: the `moved` block makes it
delete before it creates, with a gap of about 30 seconds. An apex keeps the zone's own name, so
it moves with no change.

## Requirements

No requirements.

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | n/a |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_route53_record.apex](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.asuid](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.www](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [azurerm_app_service_certificate_binding.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/app_service_certificate_binding) | resource |
| [azurerm_app_service_custom_hostname_binding.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/app_service_custom_hostname_binding) | resource |
| [azurerm_app_service_managed_certificate.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/app_service_managed_certificate) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_apex"></a> [apex](#input\_apex) | Create the record at the zone's own name, for example `vrms.io`, instead of a subdomain. | `bool` | `false` | no |
| <a name="input_azure_web_app"></a> [azure\_web\_app](#input\_azure\_web\_app) | The Web App to point the hostname at and bind it to: the `container` module's `azure_web_app` output. | <pre>object({<br/>    id                            = string<br/>    name                          = string<br/>    resource_group_name           = string<br/>    default_hostname              = string<br/>    custom_domain_verification_id = string<br/>    inbound_ip_address            = string<br/>  })</pre> | n/a | yes |
| <a name="input_subdomain"></a> [subdomain](#input\_subdomain) | DNS entry - for example, in `qa.vrms.io` the subdomain is `qa`. Leave unset with `apex = true`. | `string` | `null` | no |
| <a name="input_zone_id"></a> [zone\_id](#input\_zone\_id) | the Route 53 hosted zone id to create the entry | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_full_dns_name"></a> [full\_dns\_name](#output\_full\_dns\_name) | full dns name, i.e. `qa.vrms.io` |
<!-- END_TF_DOCS -->