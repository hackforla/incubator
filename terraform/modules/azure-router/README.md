<!-- BEGIN_TF_DOCS -->
# azure-router

Splits one hostname's traffic between several Web Apps by path, which App Service can't do
itself. On AWS the load balancer's listener rules did this; on Azure each app has its own
hostname, so a project whose frontend and backend share one (VRMS: `/api/*` to the backend,
everything else to the frontend) puts this router in front and binds the hostname to it.
Built for hackforla/incubator#320.

It creates one Linux Web App, `hfla-<project>-router-<environment>`, on the shared App Service
plan, running `utilities/nginx-router` (see `utilities/nginx-router/README.md`). Its nginx
config is rendered from `router.conf.tftpl` into the `ROUTER_CONF` app setting, so a routing
change is a Terraform change that restarts the app; no storage account or mount is involved.

Each route proxies over HTTPS to an upstream's `<name>.azurewebsites.net` hostname, with that
name as the `Host` header and the TLS server name, because App Service routes by hostname. The
upstream is resolved at request time, so it can change address without a router restart.
Routes are matched as nginx prefix locations: list them in any order, the longest matching
prefix wins, and `/` catches everything else.

Bind the hostname with the `dns-entry` module, passing this module's `azure_web_app` output.

The router has no credential sidecar: it calls nothing in AWS (decided for #320). It runs as
the project's identity, which can pull `utilities/` images from the shared registry.

Set `apex = true` for a router that serves an apex domain, whose A record points at the app's
inbound IP; the app is then created from a second, identical block carrying `prevent_destroy`,
as the `container` module does.

## Requirements

No requirements.

## Providers

| Name | Version |
|------|---------|
| <a name="provider_azapi"></a> [azapi](#provider\_azapi) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [azapi_resource.main_container](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.web_app](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource.web_app_apex](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_update_resource.basic_auth_off](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/update_resource) | resource |
| [azapi_update_resource.logs](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/update_resource) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_apex"></a> [apex](#input\_apex) | Set for a router that serves an apex domain: the app then carries `prevent_destroy`, because recreating it could change the inbound IP the apex's A record points at. Changing this on an existing router needs a one-off `moved` block. | `bool` | `false` | no |
| <a name="input_azure_project"></a> [azure\_project](#input\_azure\_project) | The project's `azure-project` module, passed whole (e.g. `azure_project = module.azure`). | <pre>object({<br/>    resource_group_id     = string<br/>    resource_group_name   = string<br/>    location              = string<br/>    identity_id           = string<br/>    identity_client_id    = string<br/>    identity_principal_id = string<br/>  })</pre> | n/a | yes |
| <a name="input_environment"></a> [environment](#input\_environment) | The environment this router serves, e.g. dev or prod. | `string` | n/a | yes |
| <a name="input_health_check_path"></a> [health\_check\_path](#input\_health\_check\_path) | Path the router answers itself, used as App Service's health check. Pick one no upstream needs. | `string` | `"/router-health"` | no |
| <a name="input_image_tag"></a> [image\_tag](#input\_image\_tag) | Tag of `utilities/nginx-router` in the shared registry, the short commit SHA `build-nginx-router.yml` pushed. | `string` | n/a | yes |
| <a name="input_log_retention_days"></a> [log\_retention\_days](#input\_log\_retention\_days) | Days to keep the router's logs on the app's file system. | `number` | `7` | no |
| <a name="input_project_name"></a> [project\_name](#input\_project\_name) | HfLA project name (vrms, home-unite-us, etc). Names the Web App `hfla-<project>-router-<environment>`. | `string` | n/a | yes |
| <a name="input_routes"></a> [routes](#input\_routes) | Path prefixes and the Web App hostname each goes to, e.g. `[{ path = "/api/", upstream_host = module.backend.azure_default_hostname }, { path = "/", upstream_host = module.frontend.azure_default_hostname }]`. Matched as nginx prefix locations: the longest matching prefix wins, so order doesn't matter. Include `/` to catch everything else. | <pre>list(object({<br/>    path          = string<br/>    upstream_host = string<br/>  }))</pre> | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_azure_default_hostname"></a> [azure\_default\_hostname](#output\_azure\_default\_hostname) | The router's `<name>.azurewebsites.net` hostname, which works before any custom hostname is bound. |
| <a name="output_azure_web_app"></a> [azure\_web\_app](#output\_azure\_web\_app) | The router's Web App, for the `dns-entry` module's `azure_web_app` input. |
<!-- END_TF_DOCS -->
