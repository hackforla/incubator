<!-- BEGIN_TF_DOCS -->
# dns-entry

This is used to create a root DNS entry in Route 53, for example "qa.vrms.io" or "staging.homeunite.us".
The Route 53 DNS entry points to incubator's main ingress (cloudfront or ALB). All services that require
web access (frontends or API backends) should use this.

Set `apex = true` (and leave `subdomain` unset) for the zone's own name, for example `vrms.io`. On
AWS that is an alias A record to the load balancer, since an apex can't be a CNAME.

## Azure

Two inputs move a hostname from the load balancer to an Azure Web App, in two steps:

1. `azure_enabled = true`, with `azure_web_app` set to the `container` module's `azure_web_app`
   output, **prepares** Azure without moving any traffic: it writes the `asuid.<hostname>` TXT
   record holding the app's verification ID and binds the hostname to the app. Azure accepts the
   binding while the hostname still points at the load balancer, because the TXT record proves
   ownership. Do this while the app runs on both clouds.
2. `target = "azure"` is the cutover. The record points at the app instead (a CNAME to its
   `<name>.azurewebsites.net`, or for an apex an A record to its inbound IP), and the module issues
   a free App Service managed certificate and binds it with SNI. Setting `target` back to `"aws"`
   rolls back.

**The cutover has a short TLS gap.** Azure only issues the managed certificate once the hostname
points at the app, so between the record changing and the certificate being bound, HTTPS to the
hostname gets App Service's own certificate, which doesn't match. HTTP is unaffected.

Records declared directly in a project's `dns.tf` (most apexes and some `www` names) can move
into this module at that project's cutover. The module names records relative to the zone
(`qa`, not `qa.vrms.io`), and Route 53 treats the two as different names to Terraform, so the move
replaces the record: a `moved` block makes it delete before it creates, with a gap of about 30
seconds.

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
| <a name="input_azure_enabled"></a> [azure\_enabled](#input\_azure\_enabled) | Prepare the hostname for an Azure Web App: write its `asuid` TXT record and bind it to the app. Moves no traffic. Needs `azure_web_app`. | `bool` | `false` | no |
| <a name="input_azure_web_app"></a> [azure\_web\_app](#input\_azure\_web\_app) | The Web App to bind the hostname to: the `container` module's `azure_web_app` output. Only used with `azure_enabled`. | <pre>object({<br/>    id                            = string<br/>    name                          = string<br/>    resource_group_name           = string<br/>    default_hostname              = string<br/>    custom_domain_verification_id = string<br/>    inbound_ip_address            = string<br/>  })</pre> | `null` | no |
| <a name="input_subdomain"></a> [subdomain](#input\_subdomain) | DNS entry - for example, in `qa.vrms.io` the subdomain is `qa`. Leave unset with `apex = true`. | `string` | `null` | no |
| <a name="input_target"></a> [target](#input\_target) | Where the record points: `aws` (the load balancer) or `azure` (the Web App, with a managed certificate). `azure` needs `azure_enabled`. | `string` | `"aws"` | no |
| <a name="input_zone_id"></a> [zone\_id](#input\_zone\_id) | the Route 53 hosted zone id to create the entry | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_full_dns_name"></a> [full\_dns\_name](#output\_full\_dns\_name) | full dns name, i.e. `qa.vrms.io` |
<!-- END_TF_DOCS -->