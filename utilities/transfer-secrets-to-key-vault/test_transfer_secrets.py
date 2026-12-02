"""Tests for transfer_secrets.py, against fake aws and az CLIs.

Run from this directory: python -m unittest -v
"""

import io
import json
import os
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from unittest import mock

import transfer_secrets as ts

PROJECT = "demo"
VAULT = "hfla-demo"
PLAIN = "plain-secret-value-0123456789"
UNDERSCORE = "underscore-secret-value-abcdef"
PG_URL = "postgresql://owner:hunter2-pg-password@db.example.org:5432/demo"
MANAGER = "secrets-manager-value-ghijkl"
DB_PASSWORD = "generated-db-password-mnopqr"
ALL_VALUES = [PLAIN, UNDERSCORE, PG_URL, MANAGER, DB_PASSWORD, "hunter2-pg-password"]


class FakeCli:
    """Plays the aws and az CLIs from dictionaries, and records every argv and every
    request body written, so tests can check where values went."""

    def __init__(self, ssm=None, manager=None, vault=None, list_error=None,
                 write_error=None):
        self.ssm = dict(ssm or {})
        self.manager = dict(manager or {})
        self.vault = dict(vault or {})
        self.list_error = list_error
        self.write_error = write_error
        self.calls = []
        self.bodies = []
        self.tags = {}

    def aws(self, args):
        self.calls.append(["aws", *args])
        if args[:2] == ["ssm", "get-parameter"]:
            name = args[args.index("--name") + 1]
            if name not in self.ssm:
                return 254, "", f"An error occurred (ParameterNotFound): {name}"
            return 0, json.dumps({"Parameter": {"Name": name, "Value": self.ssm[name]}}), ""
        if args[:2] == ["secretsmanager", "get-secret-value"]:
            name = args[args.index("--secret-id") + 1]
            if name not in self.manager:
                return 254, "", f"An error occurred (ResourceNotFoundException): {name}"
            return 0, json.dumps({"Name": name, "SecretString": self.manager[name]}), ""
        raise AssertionError(f"unexpected aws call {args}")

    def az(self, args):
        self.calls.append(["az", *args])
        if args[:3] == ["keyvault", "secret", "list"]:
            if self.list_error:
                return 1, "", self.list_error
            return 0, json.dumps(list(self.vault)), ""
        if args[:3] == ["keyvault", "secret", "show"]:
            name = args[args.index("--name") + 1]
            return 0, json.dumps(self.vault[name]), ""
        if args[0] == "rest":
            body_path = args[args.index("--body") + 1][1:]
            with open(body_path, encoding="utf-8") as f:
                body = json.load(f)
            self.bodies.append(body_path)
            if self.write_error:
                # A CLI error that echoes the value, which the script has to scrub.
                return 1, "", f"{self.write_error}: {body['value']}"
            url = args[args.index("--url") + 1]
            name = url.split("/secrets/")[1].split("?")[0]
            self.vault[name] = body["value"]
            self.tags[name] = body["tags"]
            return 0, "", ""
        raise AssertionError(f"unexpected az call {args}")


def mapping_file(entries):
    f = tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8")
    json.dump(entries, f)
    f.close()
    return f.name


STANDARD_MAPPING = [
    {"source": "/demo/backend-{environment}-plain"},
    {"source": "/demo/backend-{environment}-under_score"},
    {"source": "/demo/backend-{environment}-database_url"},
    {"source": "demo-manager-secret", "target": "backend-{environment}-manager"},
    {"source": "/demo/backend-{environment}-db-owner-password",
     "generated_db_credential": True},
]


def standard_cli(**kwargs):
    return FakeCli(
        ssm={
            "/demo/backend-test-plain": PLAIN,
            "/demo/backend-test-under_score": UNDERSCORE,
            "/demo/backend-test-database_url": PG_URL,
            "/demo/backend-test-db-owner-password": DB_PASSWORD,
        },
        manager={"demo-manager-secret": MANAGER},
        vault={
            "backend-test-plain": " ",
            "backend-test-under-score": " ",
            "backend-test-database-url": " ",
            "backend-test-manager": " ",
            "backend-test-db-owner-password": DB_PASSWORD,
        },
        **kwargs,
    )


class TransferTest(unittest.TestCase):
    def setUp(self):
        self.mapping = mapping_file(STANDARD_MAPPING)
        self.addCleanup(os.remove, self.mapping)

    def run_main(self, cli, *extra):
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.object(ts, "Cli", return_value=cli), \
                redirect_stdout(out), redirect_stderr(err):
            code = ts.main(["--project", PROJECT, "--environment", "test",
                            "--mapping", self.mapping, *extra])
        return code, out.getvalue(), err.getvalue()

    def assert_no_values(self, cli, *texts):
        for value in ALL_VALUES:
            for text in texts:
                self.assertNotIn(value, text)
            for call in cli.calls:
                self.assertNotIn(value, " ".join(call), f"value in argv: {call[:3]}")

    def outcomes(self, output):
        return [line.split("  ")[0].strip() for line in output.splitlines()[1:-1]]

    def test_copies_skips_and_refuses(self):
        cli = standard_cli()
        code, out, err = self.run_main(cli)
        self.assertEqual(
            self.outcomes(out),
            [ts.COPIED, ts.COPIED, ts.REFUSED, ts.COPIED, ts.SKIPPED],
        )
        self.assertEqual(code, 1)  # the refusal makes it non-zero
        self.assertEqual(cli.vault["backend-test-plain"], PLAIN)
        self.assertEqual(cli.vault["backend-test-under-score"], UNDERSCORE)
        self.assertEqual(cli.vault["backend-test-manager"], MANAGER)
        self.assertEqual(cli.vault["backend-test-database-url"], " ")
        for tags in cli.tags.values():
            self.assertEqual(tags, {"managed-by": "terraform-incubator"})
        self.assertIn("/demo/backend-test-database_url -> backend-test-database-url", out)
        self.assert_no_values(cli, out, err)

    def test_body_files_are_deleted(self):
        cli = standard_cli()
        self.run_main(cli)
        self.assertEqual(len(cli.bodies), 3)
        for path in cli.bodies:
            self.assertFalse(os.path.exists(path))

    def test_never_reads_a_generated_db_credential(self):
        cli = standard_cli()
        self.run_main(cli)
        for call in cli.calls:
            self.assertNotIn("/demo/backend-test-db-owner-password", call)

    def test_refuses_a_postgres_url_whatever_its_name(self):
        cli = standard_cli()
        cli.ssm["/demo/backend-test-plain"] = "  POSTGRES://x:y@host/db"
        _, out, _ = self.run_main(cli)
        self.assertEqual(self.outcomes(out)[0], ts.REFUSED)

    def test_refuses_sqlalchemy_postgres_urls(self):
        for value in ["postgresql+psycopg2://u:p@host/db", "postgres+asyncpg://u:p@host/db",
                      "PostgreSQL+pg8000://u:p@host/db"]:
            with self.subTest(value=value):
                cli = standard_cli()
                cli.ssm["/demo/backend-test-plain"] = value
                _, out, _ = self.run_main(cli)
                self.assertEqual(self.outcomes(out)[0], ts.REFUSED)
                self.assertEqual(cli.vault["backend-test-plain"], " ")

    def test_copies_values_that_only_look_like_postgres(self):
        for value in ["mongodb+srv://u:p@cluster/db", "https://postgres.example.org/",
                      "postgresql-is-not-a-scheme", "my postgres://url"]:
            with self.subTest(value=value):
                cli = standard_cli()
                cli.ssm["/demo/backend-test-plain"] = value
                _, out, _ = self.run_main(cli)
                self.assertEqual(self.outcomes(out)[0], ts.COPIED)

    def test_dry_run_writes_nothing(self):
        cli = standard_cli()
        code, out, err = self.run_main(cli, "--dry-run")
        self.assertEqual(
            self.outcomes(out),
            [ts.WOULD_COPY, ts.WOULD_COPY, ts.REFUSED, ts.WOULD_COPY, ts.SKIPPED],
        )
        self.assertTrue(out.startswith("Dry run"))
        self.assertFalse(any(call[1] == "rest" for call in cli.calls))
        self.assertEqual(cli.vault["backend-test-plain"], " ")
        self.assert_no_values(cli, out, err)

    def test_second_run_changes_nothing(self):
        cli = standard_cli()
        self.run_main(cli)
        writes = len(cli.bodies)
        _, out, _ = self.run_main(cli)
        self.assertEqual(
            self.outcomes(out),
            [ts.UNCHANGED, ts.UNCHANGED, ts.REFUSED, ts.UNCHANGED, ts.SKIPPED],
        )
        self.assertEqual(len(cli.bodies), writes)

    def test_target_not_in_vault_is_missing(self):
        cli = standard_cli()
        del cli.vault["backend-test-plain"]
        code, out, _ = self.run_main(cli)
        self.assertEqual(self.outcomes(out)[0], ts.MISSING)
        self.assertNotIn("backend-test-plain", cli.vault)
        self.assertEqual(code, 1)

    def test_aws_read_failure_carries_on(self):
        cli = standard_cli()
        del cli.ssm["/demo/backend-test-plain"]
        _, out, _ = self.run_main(cli)
        self.assertEqual(self.outcomes(out)[:2], [ts.FAILED, ts.COPIED])

    def test_write_failure_is_scrubbed(self):
        cli = standard_cli(write_error="Forbidden")
        code, out, err = self.run_main(cli)
        self.assertEqual(self.outcomes(out)[0], ts.FAILED)
        self.assertIn("<redacted>", out)
        self.assert_no_values(cli, out, err)
        self.assertEqual(code, 1)

    def test_vault_not_listable_stops_with_a_hint(self):
        cli = standard_cli(list_error="(Forbidden) Caller is not authorized. ForbiddenByRbac")
        code, out, err = self.run_main(cli)
        self.assertEqual(code, 2)
        self.assertIn("Key Vault Secrets Officer", err)
        self.assertFalse(any(call[0] == "aws" for call in cli.calls))

    def test_all_good_exits_zero(self):
        self.mapping = mapping_file(STANDARD_MAPPING[:2])
        self.addCleanup(os.remove, self.mapping)
        code, _, _ = self.run_main(standard_cli())
        self.assertEqual(code, 0)


class MappingTest(unittest.TestCase):
    def load(self, entries, environment="test"):
        path = mapping_file(entries)
        self.addCleanup(os.remove, path)
        return ts.load_mapping(path, PROJECT, environment)

    def test_default_target_follows_the_secret_module(self):
        [entry] = self.load([{"source": "/demo/backend-{environment}-gmail_client_id"}],
                            environment="prod")
        self.assertEqual(entry["source"], "/demo/backend-prod-gmail_client_id")
        self.assertEqual(entry["target"], "backend-prod-gmail-client-id")

    def test_environmentless_name(self):
        [entry] = self.load([{"source": "/demo/backend-slack-bot-token"}])
        self.assertEqual(entry["target"], "backend-slack-bot-token")

    def test_secrets_manager_needs_a_target(self):
        with self.assertRaisesRegex(ts.SetupError, "needs a `target`"):
            self.load([{"source": "demo-manager-secret"}])

    def test_other_projects_ssm_needs_a_target(self):
        with self.assertRaisesRegex(ts.SetupError, "needs a `target`"):
            self.load([{"source": "/other/backend-test-x"}])

    def test_bad_target_name(self):
        with self.assertRaisesRegex(ts.SetupError, "letters, digits"):
            self.load([{"source": "/demo/x", "target": "has_underscore"}])

    def test_duplicate_target(self):
        with self.assertRaisesRegex(ts.SetupError, "as entry 1 does"):
            self.load([{"source": "/demo/a_b"}, {"source": "/demo/a-b"}])

    def test_unknown_key(self):
        with self.assertRaisesRegex(ts.SetupError, "unknown keys: tagret"):
            self.load([{"source": "/demo/x", "tagret": "y"}])

    def test_empty(self):
        with self.assertRaisesRegex(ts.SetupError, "at least one entry"):
            self.load([])


if __name__ == "__main__":
    unittest.main()
