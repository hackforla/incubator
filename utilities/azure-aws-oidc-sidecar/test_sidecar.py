"""Tests for sidecar.py, against a fake managed identity endpoint and a fake STS.

Run from this directory: python -m unittest -v
"""

import json
import logging
import threading
import unittest
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import sidecar

TOKEN = "fake-azure-token-0123456789"
SECRET = "fake-secret-access-key-abcdef"
SESSION = "fake-session-token-ghijkl"
EXPIRATION = "2030-01-01T01:00:00Z"
EXPIRY = 1893459600  # EXPIRATION as epoch seconds

STS_OK = f"""<AssumeRoleWithWebIdentityResponse xmlns="https://sts.amazonaws.com/doc/2011-06-15/">
  <AssumeRoleWithWebIdentityResult>
    <Credentials>
      <AccessKeyId>ASIAFAKE</AccessKeyId>
      <SecretAccessKey>{SECRET}</SecretAccessKey>
      <SessionToken>{SESSION}</SessionToken>
      <Expiration>{EXPIRATION}</Expiration>
    </Credentials>
  </AssumeRoleWithWebIdentityResult>
</AssumeRoleWithWebIdentityResponse>"""

STS_DENIED = """<ErrorResponse xmlns="https://sts.amazonaws.com/doc/2011-06-15/">
  <Error><Type>Sender</Type><Code>AccessDenied</Code><Message>Not authorized to perform sts:AssumeRoleWithWebIdentity</Message></Error>
</ErrorResponse>"""


class FakeAzureAndSts:
    """One local server playing both the managed identity endpoint (GET) and STS (POST)."""

    def __init__(self):
        self.identity_status = 200
        self.sts_status = 200
        self.sts_body = STS_OK
        self.identity_requests = []
        self.sts_requests = []
        fake = self

        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                fake.identity_requests.append((self.path, self.headers.get("X-IDENTITY-HEADER")))
                body = json.dumps({"access_token": TOKEN, "expires_on": "1893459600"}).encode()
                self.send_response(fake.identity_status)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def do_POST(self):
                length = int(self.headers["Content-Length"])
                fake.sts_requests.append(urllib.parse.parse_qs(self.rfile.read(length).decode()))
                body = fake.sts_body.encode()
                self.send_response(fake.sts_status)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def log_message(self, *args):
                pass

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.url = f"http://127.0.0.1:{self.server.server_address[1]}/"
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def close(self):
        self.server.shutdown()
        self.server.server_close()


class SidecarTest(unittest.TestCase):
    def setUp(self):
        self.fake = FakeAzureAndSts()
        self.addCleanup(self.fake.close)
        self.now = EXPIRY - 3600
        self.config = sidecar.load_config({
            "SIDECAR_ROLE_ARN": "arn:aws:iam::123456789012:role/test",
            "SIDECAR_IDENTITY_CLIENT_ID": "identity-client-id",
            "SIDECAR_STS_ENDPOINT": self.fake.url,
            "SIDECAR_PORT": "0",
            "IDENTITY_ENDPOINT": self.fake.url + "msi/token",
            "IDENTITY_HEADER": "identity-header-value",
            "WEBSITE_SITE_NAME": "vrms-backend-stage",
        })
        self.provider = sidecar.CredentialProvider(self.config, clock=lambda: self.now)
        self.server = sidecar.make_server(self.config, self.provider)
        self.url = f"http://127.0.0.1:{self.server.server_address[1]}/"
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)

    def get(self, method="GET"):
        request = urllib.request.Request(self.url, method=method)
        try:
            with urllib.request.urlopen(request, timeout=5) as response:
                return response.status, json.loads(response.read() or b"null")
        except urllib.error.HTTPError as e:
            return e.code, json.loads(e.read() or b"null")

    def test_serves_container_credentials_format(self):
        status, body = self.get()
        self.assertEqual(status, 200)
        self.assertEqual(body, {
            "AccessKeyId": "ASIAFAKE",
            "SecretAccessKey": SECRET,
            "Token": SESSION,
            "Expiration": EXPIRATION,
        })

    def test_requests_token_for_audience_and_identity(self):
        self.get()
        path, header = self.fake.identity_requests[0]
        query = urllib.parse.parse_qs(urllib.parse.urlparse(path).query)
        self.assertEqual(urllib.parse.urlparse(path).path, "/msi/token")
        self.assertEqual(header, "identity-header-value")
        self.assertEqual(query, {
            "api-version": ["2019-08-01"],
            "resource": [sidecar.DEFAULT_AUDIENCE],
            "client_id": ["identity-client-id"],
        })

    def test_assumes_role_with_the_token(self):
        self.get()
        form = self.fake.sts_requests[0]
        self.assertEqual(form["Action"], ["AssumeRoleWithWebIdentity"])
        self.assertEqual(form["RoleArn"], ["arn:aws:iam::123456789012:role/test"])
        self.assertEqual(form["WebIdentityToken"], [TOKEN])
        self.assertEqual(form["RoleSessionName"], ["azure-vrms-backend-stage"])
        self.assertEqual(form["DurationSeconds"], ["3600"])

    def test_caches_until_twenty_minutes_before_expiry(self):
        self.get()
        self.now = EXPIRY - sidecar.REFRESH_BEFORE_SECONDS - 1
        self.get()
        self.assertEqual(len(self.fake.sts_requests), 1)
        self.now = EXPIRY - sidecar.REFRESH_BEFORE_SECONDS
        self.get()
        self.assertEqual(len(self.fake.sts_requests), 2)
        self.assertEqual(len(self.fake.identity_requests), 2)

    def test_concurrent_requests_make_one_exchange(self):
        threads = [threading.Thread(target=self.get) for _ in range(10)]
        for t in threads:
            t.start()
        for t in threads:
            t.join()
        self.assertEqual(len(self.fake.sts_requests), 1)

    def test_identity_failure_is_500_and_retried(self):
        self.fake.identity_status = 500
        status, body = self.get()
        self.assertEqual(status, 500)
        self.assertNotIn("AccessKeyId", body)
        self.assertEqual(len(self.fake.sts_requests), 0)
        self.fake.identity_status = 200
        self.assertEqual(self.get()[0], 200)

    def test_sts_failure_is_500_and_logs_code(self):
        self.fake.sts_status = 403
        self.fake.sts_body = STS_DENIED
        with self.assertLogs("credential-sidecar", logging.ERROR) as logs:
            status, _ = self.get()
        self.assertEqual(status, 500)
        self.assertIn("AccessDenied", "\n".join(logs.output))

    def test_only_get_is_allowed(self):
        for method in ("POST", "PUT", "DELETE"):
            self.assertEqual(self.get(method)[0], 405)
        self.assertEqual(len(self.fake.identity_requests), 0)

    def test_never_logs_a_secret(self):
        with self.assertLogs("credential-sidecar", logging.DEBUG) as logs:
            self.get()
            self.fake.sts_status = 403
            self.fake.sts_body = STS_DENIED
            self.now = EXPIRY
            self.get()
        output = "\n".join(logs.output)
        self.assertIn("got credentials", output)
        for secret in (TOKEN, SECRET, SESSION, "identity-header-value"):
            self.assertNotIn(secret, output)

    def test_listens_on_loopback_only(self):
        self.assertEqual(self.server.server_address[0], "127.0.0.1")


class ConfigTest(unittest.TestCase):
    def test_requires_role_and_identity_endpoint(self):
        with self.assertRaises(sidecar.SidecarError) as e:
            sidecar.load_config({})
        self.assertIn("SIDECAR_ROLE_ARN", str(e.exception))
        self.assertIn("IDENTITY_ENDPOINT", str(e.exception))

    def test_defaults(self):
        config = sidecar.load_config({
            "SIDECAR_ROLE_ARN": "arn", "IDENTITY_ENDPOINT": "x", "IDENTITY_HEADER": "y",
        })
        self.assertEqual(config["port"], 8001)
        self.assertEqual(config["audience"], sidecar.DEFAULT_AUDIENCE)
        self.assertEqual(config["sts_endpoint"], "https://sts.us-west-2.amazonaws.com/")
        self.assertEqual(config["client_id"], "")

    def test_region_picks_sts_endpoint(self):
        config = sidecar.load_config({
            "SIDECAR_ROLE_ARN": "arn", "IDENTITY_ENDPOINT": "x", "IDENTITY_HEADER": "y",
            "AWS_REGION": "us-east-1",
        })
        self.assertEqual(config["sts_endpoint"], "https://sts.us-east-1.amazonaws.com/")

    def test_session_name_is_sanitized_and_capped(self):
        self.assertEqual(sidecar.session_name("my app/ü"), "azure-my-app--")
        self.assertEqual(len(sidecar.session_name("x" * 100)), 64)
        self.assertEqual(sidecar.session_name(None), "azure-app")


if __name__ == "__main__":
    unittest.main()
