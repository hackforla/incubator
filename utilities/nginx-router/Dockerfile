# The Incubator's nginx router (hackforla/incubator#320). See README.md.
#
# Stock nginx with one entrypoint script that writes the routing config from the ROUTER_CONF
# app setting. App Service does not run startup commands through a shell, so the config can't
# be written by a startup command; the official image's /docker-entrypoint.d/ hook does it
# instead, before nginx starts.
FROM nginx:1.28-alpine

COPY 25-router-conf.sh /docker-entrypoint.d/25-router-conf.sh
# Strip CRs in case the script was checked out on Windows with autocrlf.
RUN sed -i 's/\r$//' /docker-entrypoint.d/25-router-conf.sh \
 && chmod +x /docker-entrypoint.d/25-router-conf.sh
