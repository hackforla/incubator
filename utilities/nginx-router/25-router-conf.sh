#!/bin/sh
# Writes the router's nginx config from the ROUTER_CONF environment variable (an App Service
# app setting), replacing __RESOLVER__ with the container's DNS server so nginx resolves its
# upstreams at request time. Run by the official nginx image's entrypoint before nginx starts;
# a failure here stops the container rather than starting nginx with the stock config.
set -eu

if [ -z "${ROUTER_CONF:-}" ]; then
    echo "$0: ROUTER_CONF is empty or unset; refusing to start with the stock config" >&2
    exit 1
fi

resolver=$(awk '/^nameserver/ { print $2; exit }' /etc/resolv.conf)
if [ -z "$resolver" ]; then
    echo "$0: no nameserver in /etc/resolv.conf" >&2
    exit 1
fi
case "$resolver" in
    *:*) resolver="[$resolver]" ;;  # IPv6 addresses need brackets in nginx's resolver
esac

printf '%s\n' "$ROUTER_CONF" | sed "s/__RESOLVER__/$resolver/g" > /etc/nginx/conf.d/default.conf
echo "$0: wrote /etc/nginx/conf.d/default.conf (resolver $resolver)"
nginx -t
