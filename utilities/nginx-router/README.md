# nginx router

A stock `nginx` image for splitting one hostname's traffic between several Web Apps by path,
which App Service can't do itself. Built for VRMS (hackforla/incubator#320), whose `/api/*`
requests go to its backend and everything else to its frontend. The `azure-router` Terraform
module runs it.

## How it works

The routing config comes from the `ROUTER_CONF` app setting. At start, the official nginx
entrypoint runs `25-router-conf.sh` from `/docker-entrypoint.d/`, which:

1. refuses to start if `ROUTER_CONF` is empty, rather than serving nginx's default page;
2. replaces `__RESOLVER__` in it with the container's DNS server from `/etc/resolv.conf`
   (bracketed if it's IPv6);
3. writes it to `/etc/nginx/conf.d/default.conf` and runs `nginx -t`.

A config that uses `proxy_pass` with a variable and a `resolver __RESOLVER__` line resolves its
upstreams at request time, so an upstream's address can change without restarting the router.

Why not a startup command: App Service doesn't run a sitecontainer's startup command through a
shell, so it can't write a file and then start nginx. Why not a mounted storage blob: it needs a
storage account and an access key for something an app setting holds.

## Building

`.github/workflows/build-nginx-router.yml` tests the image on every pull request that touches this
folder: it starts it with `test/router.conf` and checks it answers, and checks that an empty
`ROUTER_CONF` stops it. On `main` it also pushes `utilities/nginx-router:<short sha>` to the shared
registry, logged in as `incubator-tf-apply`, whose only push rights are on `utilities/`.

Every project's app identity can pull `utilities/` (see the `azure-project` module), so any project's
router can run it.

## Testing locally

```bash
docker build -t nginx-router:test utilities/nginx-router
docker run --rm -p 8080:80 -e ROUTER_CONF="$(cat utilities/nginx-router/test/router.conf)" nginx-router:test
curl localhost:8080/router-health
```
