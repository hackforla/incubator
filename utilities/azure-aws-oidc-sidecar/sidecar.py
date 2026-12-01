"""Serve AWS credentials to an Azure App Service app, from its managed identity.

Runs as a sidecar container next to the app. When the app's AWS SDK asks for
credentials (because AWS_CONTAINER_CREDENTIALS_FULL_URI points here), it gets a
managed identity token from App Service, exchanges it for temporary AWS credentials
with STS AssumeRoleWithWebIdentity, and returns them in the format the SDKs' container
credential provider expects. See README.md and hackforla/incubator#312.

Standard library only, so there is nothing to keep patched besides the base image.
"""

import json
import logging
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

log = logging.getLogger("credential-sidecar")

# The incubator's shared token audience, incubator-aws-credential-audience
# (terraform/platform/azure-main.tf). AWS's IAM OIDC provider trusts tokens for it.
DEFAULT_AUDIENCE = "bb422364-5f6c-4950-bc83-170463db0a53"

# Ask STS for an hour, and fetch fresh credentials once less than 20 minutes are left.
# AWS SDKs start refreshing about 15 minutes before expiry; if this window were shorter,
# an SDK would keep asking and keep getting back the same nearly expired credentials.
SESSION_SECONDS = 3600
REFRESH_BEFORE_SECONDS = 20 * 60

HTTP_TIMEOUT_SECONDS = 10
STS_NS = {"sts": "https://sts.amazonaws.com/doc/2011-06-15/"}


class SidecarError(Exception):
    """A failure whose message is safe to log: it never contains a token or credential."""


def session_name(site_name):
    """azure-<site>, reduced to the characters and length STS accepts."""
    name = re.sub(r"[^\w+=,.@-]", "-", "azure-" + (site_name or "app"), flags=re.ASCII)
    return name[:64]


def load_config(env):
    missing = [k for k in ("SIDECAR_ROLE_ARN", "IDENTITY_ENDPOINT", "IDENTITY_HEADER") if not env.get(k)]
    if missing:
        raise SidecarError("missing environment variables: " + ", ".join(missing))
    region = env.get("AWS_REGION") or env.get("AWS_DEFAULT_REGION") or "us-west-2"
    return {
        "role_arn": env["SIDECAR_ROLE_ARN"],
        "identity_endpoint": env["IDENTITY_ENDPOINT"],
        "identity_header": env["IDENTITY_HEADER"],
        "client_id": env.get("SIDECAR_IDENTITY_CLIENT_ID", ""),
        "audience": env.get("SIDECAR_AUDIENCE") or DEFAULT_AUDIENCE,
        "sts_endpoint": env.get("SIDECAR_STS_ENDPOINT") or f"https://sts.{region}.amazonaws.com/",
        "session_name": env.get("SIDECAR_SESSION_NAME") or session_name(env.get("WEBSITE_SITE_NAME")),
        "port": int(env.get("SIDECAR_PORT") or 8001),
    }


class CredentialProvider:
    def __init__(self, config, clock=time.time):
        self.config = config
        self.clock = clock
        self.lock = threading.Lock()
        self.cached = None  # (response dict, expiry as epoch seconds)

    def get(self):
        with self.lock:
            if self.cached is None or self.clock() >= self.cached[1] - REFRESH_BEFORE_SECONDS:
                self.cached = self._fetch()
                log.info(
                    "got credentials for %s, expiring %s",
                    self.config["role_arn"],
                    self.cached[0]["Expiration"],
                )
            return self.cached[0]

    def _fetch(self):
        return self._assume_role(self._azure_token())

    def _azure_token(self):
        query = {"api-version": "2019-08-01", "resource": self.config["audience"]}
        if self.config["client_id"]:
            query["client_id"] = self.config["client_id"]
        request = urllib.request.Request(
            self.config["identity_endpoint"] + "?" + urllib.parse.urlencode(query),
            headers={"X-IDENTITY-HEADER": self.config["identity_header"]},
        )
        try:
            with urllib.request.urlopen(request, timeout=HTTP_TIMEOUT_SECONDS) as response:
                body = json.load(response)
        except urllib.error.HTTPError as e:
            raise SidecarError(f"managed identity endpoint returned HTTP {e.code}") from None
        except (urllib.error.URLError, OSError, ValueError) as e:
            raise SidecarError(f"managed identity request failed: {type(e).__name__}") from None
        token = body.get("access_token")
        if not token:
            raise SidecarError("managed identity response had no access_token")
        return token

    def _assume_role(self, token):
        form = urllib.parse.urlencode({
            "Action": "AssumeRoleWithWebIdentity",
            "Version": "2011-06-15",
            "RoleArn": self.config["role_arn"],
            "RoleSessionName": self.config["session_name"],
            "WebIdentityToken": token,
            "DurationSeconds": str(SESSION_SECONDS),
        }).encode()
        request = urllib.request.Request(self.config["sts_endpoint"], data=form, method="POST")
        try:
            with urllib.request.urlopen(request, timeout=HTTP_TIMEOUT_SECONDS) as response:
                root = ET.fromstring(response.read())
        except urllib.error.HTTPError as e:
            raise SidecarError(f"STS returned HTTP {e.code}: {sts_error(e.read())}") from None
        except (urllib.error.URLError, OSError, ET.ParseError) as e:
            raise SidecarError(f"STS request failed: {type(e).__name__}") from None

        creds = root.find(".//sts:Credentials", STS_NS)
        if creds is None:
            raise SidecarError("STS response had no Credentials")
        values = {f: creds.findtext(f"sts:{f}", namespaces=STS_NS) for f in
                  ("AccessKeyId", "SecretAccessKey", "SessionToken", "Expiration")}
        if not all(values.values()):
            raise SidecarError("STS response was missing a credential field")
        expiry = datetime.fromisoformat(values["Expiration"]).timestamp()
        return (
            {
                "AccessKeyId": values["AccessKeyId"],
                "SecretAccessKey": values["SecretAccessKey"],
                "Token": values["SessionToken"],
                "Expiration": values["Expiration"],
            },
            expiry,
        )


def sts_error(body):
    """STS's error code and message. They describe the request, never echo the token."""
    try:
        error = ET.fromstring(body).find(".//sts:Error", STS_NS)
        return f"{error.findtext('sts:Code', namespaces=STS_NS)}: {error.findtext('sts:Message', namespaces=STS_NS)}"
    except (ET.ParseError, AttributeError):
        return "unreadable error response"


def make_handler(provider):
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            try:
                body, status = provider.get(), 200
            except SidecarError as e:
                log.error("could not get credentials: %s", e)
                body, status = {"message": "credential sidecar could not get credentials"}, 500
            except Exception as e:  # never let a traceback, which could hold a value, reach the log
                log.error("could not get credentials: unexpected %s", type(e).__name__)
                body, status = {"message": "credential sidecar could not get credentials"}, 500
            data = json.dumps(body).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def _not_allowed(self):
            self.send_response(405)
            self.send_header("Allow", "GET")
            self.send_header("Content-Length", "0")
            self.end_headers()

        do_POST = do_PUT = do_DELETE = do_PATCH = _not_allowed

        def log_message(self, format, *args):  # no access log
            pass

    return Handler


def make_server(config, provider):
    # Loopback only: the app reaches it at 127.0.0.1, and nothing else should.
    return ThreadingHTTPServer(("127.0.0.1", config["port"]), make_handler(provider))


def main():
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    try:
        config = load_config(os.environ)
    except (SidecarError, ValueError) as e:
        log.error("%s", e)
        return 1
    server = make_server(config, CredentialProvider(config))
    log.info("serving credentials for %s on 127.0.0.1:%d", config["role_arn"], config["port"])
    server.serve_forever()
    return 0


if __name__ == "__main__":
    sys.exit(main())
