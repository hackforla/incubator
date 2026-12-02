"""Copy a project's secret values from AWS into its Azure Key Vault, without showing them.

Reads each value from SSM Parameter Store or Secrets Manager and writes it to a secret
that Terraform has already declared in the project's Key Vault (modules/secret with
azure_enabled). Prints only names and outcomes. See README.md and
hackforla/incubator#315.

Standard library only. It calls the `aws` and `az` CLIs, so it uses whatever they are
signed in as.
"""

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

# The tags Terraform sets on every Key Vault secret (modules/secret). Writing exactly
# these keeps the next plan clean; `az keyvault secret set --file` would add a
# `file-encoding` tag and leave a tags-only change on every copied secret.
TAGS = {"managed-by": "terraform-incubator"}

KEY_VAULT_API_VERSION = "7.4"
KEY_VAULT_RESOURCE = "https://vault.azure.net"
KEY_VAULT_NAME_PATTERN = re.compile(r"^[0-9A-Za-z-]{1,127}$")

# A copied connection string would point the app back at RDS with the old credentials.
# These have to be rebuilt from the new server's host and credentials instead. Matches
# postgres:// and postgresql://, with or without a SQLAlchemy driver suffix such as
# postgresql+psycopg2:// (Home Unite Us qa's DATABASE_URL uses that form).
REFUSED_SCHEME = re.compile(r"^postgres(?:ql)?(?:\+[a-z0-9_]+)?://", re.IGNORECASE)

MAPPING_KEYS = {"source", "target", "generated_db_credential"}

COPIED = "copied"
WOULD_COPY = "would copy"
UNCHANGED = "unchanged"
SKIPPED = "skipped"
REFUSED = "refused"
MISSING = "missing"
FAILED = "failed"

# Outcomes that make the run exit non-zero.
PROBLEMS = {REFUSED, MISSING, FAILED}


class SetupError(Exception):
    """A problem that stops the whole run before anything is read or written."""


class EntryError(Exception):
    """A problem with one entry. The run carries on with the rest."""


class Cli:
    """Runs the aws and az CLIs. Values only ever pass through stdout, never argv."""

    def __init__(self, aws_profile=None, aws_region=None):
        self.aws_profile = aws_profile
        self.aws_region = aws_region

    def run(self, program, args):
        # On Windows `az` is a .cmd file, so its arguments pass through cmd.exe, which
        # breaks on characters such as ( ) & | ^ %. Keep az arguments free of them: Key
        # Vault names allow only letters, digits and hyphens, and the queries here use none.
        path = shutil.which(program)
        if path is None:
            raise SetupError(f"`{program}` was not found on PATH.")
        env = dict(os.environ, PYTHONUTF8="1", PYTHONIOENCODING="utf-8")
        result = subprocess.run(
            [path, *args],
            capture_output=True,
            encoding="utf-8",
            errors="replace",
            env=env,
            check=False,
        )
        return result.returncode, result.stdout, result.stderr

    def aws(self, args):
        extra = []
        if self.aws_profile:
            extra += ["--profile", self.aws_profile]
        if self.aws_region:
            extra += ["--region", self.aws_region]
        return self.run("aws", [*args, *extra, "--output", "json"])

    def az(self, args):
        return self.run("az", args)


def scrub(text, value):
    """Remove a secret value from text before it is printed, in case a CLI echoed it."""
    text = text.strip()
    if value:
        text = text.replace(value, "<redacted>")
    return text


def load_mapping(path, project, environment):
    """Read and check the whole mapping before anything runs, so a typo stops the run
    rather than leaving it half done."""
    try:
        with open(path, encoding="utf-8") as f:
            raw = json.load(f)
    except (OSError, json.JSONDecodeError) as e:
        raise SetupError(f"Could not read the mapping file {path}: {e}") from None

    if not isinstance(raw, list) or not raw:
        raise SetupError("The mapping file must be a JSON list with at least one entry.")

    entries = []
    targets = {}
    for number, item in enumerate(raw, start=1):
        where = f"Mapping entry {number}"
        if not isinstance(item, dict):
            raise SetupError(f"{where} is not an object.")
        unknown = set(item) - MAPPING_KEYS
        if unknown:
            raise SetupError(f"{where} has unknown keys: {', '.join(sorted(unknown))}.")
        source = item.get("source")
        if not isinstance(source, str) or not source:
            raise SetupError(f"{where} needs a `source`.")
        generated = item.get("generated_db_credential", False)
        if not isinstance(generated, bool):
            raise SetupError(f"{where}: `generated_db_credential` must be true or false.")

        source = source.replace("{environment}", environment)
        target = item.get("target")
        if target is None:
            target = default_target(source, project)
            if target is None:
                raise SetupError(
                    f"{where} ({source}) needs a `target`: only an SSM name starting "
                    f"with /{project}/ has a default."
                )
        elif not isinstance(target, str):
            raise SetupError(f"{where}: `target` must be a string.")
        target = target.replace("{environment}", environment)

        if not KEY_VAULT_NAME_PATTERN.match(target):
            raise SetupError(
                f"{where}: Key Vault name {target!r} may contain only letters, digits "
                "and hyphens, up to 127 characters."
            )
        if target.lower() in targets:
            raise SetupError(
                f"{where} writes to {target}, as entry {targets[target.lower()]} does."
            )
        targets[target.lower()] = number
        entries.append({"source": source, "target": target, "generated": generated})
    return entries


def default_target(source, project):
    """modules/secret's naming rule: /<project>/<rest> in SSM is <rest> in Key Vault,
    with `_` turned into `-`. Returns None for anything else."""
    prefix = f"/{project}/"
    if not source.startswith(prefix) or len(source) == len(prefix):
        return None
    return source[len(prefix):].replace("_", "-")


def list_vault_secrets(cli, vault):
    """Names of the secrets in the vault, lowercased. Key Vault names are
    case-insensitive. Fails the whole run if the vault can't be listed."""
    code, out, err = cli.az(
        ["keyvault", "secret", "list", "--vault-name", vault,
         "--query", "[].name", "--output", "json"]
    )
    if code != 0:
        message = err.strip()
        if "forbidden" in message.lower():
            # az's 403 runs to 40 lines, repeated twice; its first line says enough.
            raise SetupError(
                f"Could not list the secrets in {vault}: {message.splitlines()[0]}\n"
                "You need Key Vault Secrets Officer on the vault (see README.md). "
                "Owner on the subscription does not include it."
            )
        raise SetupError(f"Could not list the secrets in {vault}:\n{message}")
    try:
        return {name.lower() for name in json.loads(out)}
    except (json.JSONDecodeError, AttributeError, TypeError):
        raise SetupError(f"Could not read the list of secrets in {vault}.") from None


def read_aws_value(cli, source):
    """The value of an SSM parameter (a name starting with /) or a Secrets Manager
    secret (anything else)."""
    if source.startswith("/"):
        code, out, err = cli.aws(
            ["ssm", "get-parameter", "--name", source, "--with-decryption"]
        )
        field = ("Parameter", "Value")
    else:
        code, out, err = cli.aws(
            ["secretsmanager", "get-secret-value", "--secret-id", source]
        )
        field = ("SecretString",)
    if code != 0:
        # Nothing has been read, so there is no value to scrub.
        raise EntryError(f"could not read it from AWS: {err.strip()}")
    try:
        value = json.loads(out)
        for key in field:
            value = value[key]
    except (json.JSONDecodeError, KeyError, TypeError):
        raise EntryError(
            "AWS returned no string value (a binary Secrets Manager secret isn't supported)"
        ) from None
    if not isinstance(value, str):
        raise EntryError("AWS returned no string value")
    return value


def read_vault_value(cli, vault, target):
    code, out, err = cli.az(
        ["keyvault", "secret", "show", "--vault-name", vault, "--name", target,
         "--query", "value", "--output", "json"]
    )
    if code != 0:
        raise EntryError(f"could not read the current Key Vault value: {err.strip()}")
    try:
        value = json.loads(out)
    except json.JSONDecodeError:
        raise EntryError("could not read the current Key Vault value") from None
    return value if isinstance(value, str) else None


def write_vault_value(cli, vault, target, value):
    """PUT the secret through the Key Vault REST API. The body, which holds the value,
    goes in a temporary file readable only by this user, deleted straight afterwards."""
    url = (
        f"https://{vault}.vault.azure.net/secrets/{target}"
        f"?api-version={KEY_VAULT_API_VERSION}"
    )
    fd, path = tempfile.mkstemp(prefix="kv-", suffix=".json")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump({"value": value, "tags": TAGS}, f)
        code, _, err = cli.az(
            ["rest", "--method", "put", "--url", url,
             "--resource", KEY_VAULT_RESOURCE,
             "--headers", "Content-Type=application/json",
             "--body", f"@{path}", "--output", "none"]
        )
    finally:
        os.remove(path)
    if code != 0:
        raise EntryError(f"could not write it: {scrub(err, value)}")


def transfer(cli, entries, vault, dry_run, out=print):
    """Handle every entry and return the list of (entry, outcome, detail)."""
    existing = list_vault_secrets(cli, vault)
    results = []
    for entry in entries:
        source, target = entry["source"], entry["target"]
        value = None
        try:
            if entry["generated"]:
                outcome, detail = SKIPPED, "generated database credential"
            elif target.lower() not in existing:
                outcome, detail = MISSING, (
                    f"{target} isn't in {vault}; declare it in Terraform first"
                )
            else:
                value = read_aws_value(cli, source)
                if REFUSED_SCHEME.match(value.strip()):
                    outcome, detail = REFUSED, (
                        "a Postgres connection string; rebuild it for the new server"
                    )
                elif read_vault_value(cli, vault, target) == value:
                    outcome, detail = UNCHANGED, "Key Vault already holds this value"
                elif dry_run:
                    outcome, detail = WOULD_COPY, ""
                else:
                    write_vault_value(cli, vault, target, value)
                    outcome, detail = COPIED, ""
        except EntryError as e:
            outcome, detail = FAILED, scrub(str(e), value)
        finally:
            value = None
        results.append((entry, outcome, detail))
        line = f"{outcome:<10}  {source} -> {target}"
        if detail:
            line += f"  ({detail})"
        out(line)
    return results


def summary(results):
    counts = {}
    for _, outcome, _ in results:
        counts[outcome] = counts.get(outcome, 0) + 1
    return ", ".join(f"{n} {outcome}" for outcome, n in counts.items())


def parse_args(argv):
    parser = argparse.ArgumentParser(
        description="Copy a project's secret values from AWS into its Azure Key Vault.",
    )
    parser.add_argument("--project", required=True,
                        help="HfLA project name, as in the Incubator's Terraform")
    parser.add_argument("--environment", required=True,
                        help="the environment, filled in for {environment} in the mapping")
    parser.add_argument("--mapping", required=True,
                        help="the JSON mapping file (see README.md)")
    parser.add_argument("--vault",
                        help="the Key Vault name; default hfla-<project>")
    parser.add_argument("--dry-run", action="store_true",
                        help="read and check everything, but write nothing")
    parser.add_argument("--aws-profile", help="AWS CLI profile; default the ambient one")
    parser.add_argument("--aws-region", help="AWS region; default the profile's")
    return parser.parse_args(argv)


def main(argv=None):
    args = parse_args(argv)
    vault = args.vault or f"hfla-{args.project}"
    cli = Cli(aws_profile=args.aws_profile, aws_region=args.aws_region)
    try:
        entries = load_mapping(args.mapping, args.project, args.environment)
        mode = "Dry run: nothing will be written. " if args.dry_run else ""
        print(f"{mode}{len(entries)} entries, {args.project} {args.environment} -> {vault}",
              flush=True)
        results = transfer(cli, entries, vault, args.dry_run)
    except SetupError as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    print(summary(results))
    return 1 if any(outcome in PROBLEMS for _, outcome, _ in results) else 0


if __name__ == "__main__":
    sys.exit(main())
