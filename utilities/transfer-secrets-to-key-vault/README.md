# Transfer secrets to Key Vault

Copies a project's secret values from AWS (SSM Parameter Store or Secrets Manager) into
its Azure Key Vault when the project moves to Azure, without anyone seeing them. Built for
[hackforla/incubator#315](https://github.com/hackforla/incubator/issues/315).

It prints only names and outcomes. Values are read into memory, never passed on a command
line, and never printed. Each write goes through a temporary file readable only by you,
deleted straight afterwards.

## When you need it

Most secrets don't need copying. The `secret` module writes one value to both SSM and Key
Vault when a project turns on `azure_enabled`, so a generated value, a database password
for example, is already the same in both places. Copy only:

- values someone set by hand in SSM after Terraform created the parameter (VRMS's Gmail
  and Slack secrets, for example);
- values that live in Secrets Manager, which the `secret` module doesn't write.

Run it after the project's `azure_enabled` change has been applied, so the Key Vault
secrets exist. **It never creates a secret:** an entry whose Key Vault secret Terraform
hasn't declared is reported as `missing`.

**Connection strings are refused, not copied.** Any value starting with `postgres://` or
`postgresql://`, including SQLAlchemy forms with a driver such as `postgresql+psycopg2://`,
is refused, whatever its name, because it would point the app back at RDS with the old
credentials. Rebuild it from the Azure server's host and the new credentials
instead. Other schemes, such as VRMS's `mongodb+srv://`, are copied as they are.

## What you need

- The `aws` CLI, signed in to the Incubator account (`035866691871`) with read access to
  the parameters and secrets.
- The `az` CLI, signed in to the CIVIC TECH STRUCTURE tenant, with **Key Vault Secrets
  Officer** on the project's vault. Owner on the subscription is not enough: it gives no
  access to vault data. Until hackforla/devops-security#242 gives `azure-ops-leads` this
  role, ask for it to be granted by hand.
- Python 3.9 or later. Nothing to install.

## The mapping file

A JSON list, one entry per secret:

```json
[
  { "source": "/vrms/backend-{environment}-database-url" },
  { "source": "/vrms/backend-slack-bot-token" },
  { "source": "vrms-example-api-key", "target": "backend-{environment}-example-api-key" },
  { "source": "/vrms/backend-{environment}-db-owner-password", "generated_db_credential": true }
]
```

The third entry only shows the Secrets Manager form. No project has a Secrets Manager value
to copy today: Home Unite Us's serve Cognito, which stays in AWS.

| Key | Needed | Meaning |
|---|---|---|
| `source` | yes | Where the value is in AWS. A name starting with `/` is an SSM parameter; anything else is a Secrets Manager secret. |
| `target` | for Secrets Manager | The Key Vault secret name. Left out, it follows the `secret` module's rule: `/<project>/` is dropped and `_` becomes `-`, so `/vrms/backend-dev-gmail_client_id` becomes `backend-dev-gmail-client-id`. |
| `generated_db_credential` | no | `true` skips the entry without reading it. Database credentials are generated afresh for the new server. |

`{environment}` in `source` or `target` is replaced with `--environment`, so one file can
serve every environment. The whole file is checked before anything runs: an unknown key,
an invalid Key Vault name or two entries writing to the same secret stops the run.

## Running it

Start with a dry run. It reads and checks everything and writes nothing:

```bash
python transfer_secrets.py --project vrms --environment dev --mapping vrms.json --dry-run
python transfer_secrets.py --project vrms --environment dev --mapping vrms.json
```

| Option | Default |
|---|---|
| `--vault` | `hfla-<project>`, the vault `azure-project` creates |
| `--aws-profile` | the ambient AWS profile |
| `--aws-region` | the profile's region |

Example output:

```
2 entries, vrms dev -> hfla-vrms
copied      /vrms/backend-dev-database-url -> backend-dev-database-url
skipped     /vrms/backend-dev-db-owner-password -> backend-dev-db-owner-password  (generated database credential)
1 copied, 1 skipped
```

Running it again is safe: a secret that already holds the value is reported as
`unchanged` and not written again.

## Outcomes

| Outcome | Meaning |
|---|---|
| `copied` | Written to Key Vault. |
| `would copy` | Dry run: would be written. |
| `unchanged` | Key Vault already holds this value; nothing written. |
| `skipped` | Marked `generated_db_credential`; not read. |
| `refused` | A Postgres connection string; rebuild it instead. |
| `missing` | The Key Vault secret doesn't exist; declare it in Terraform and apply first. |
| `failed` | Reading or writing failed; the reason is shown, with any value removed. |

A failure doesn't stop the other entries. The run exits 1 if anything was refused,
missing or failed, 2 if it couldn't start (a bad mapping file, or a vault it can't list),
and 0 otherwise.

## Tags

Each write sets exactly the tags the `secret` module sets (`managed-by =
terraform-incubator`), so the next plan shows no change. It writes through the Key Vault
REST API rather than `az keyvault secret set --file`, which would add a `file-encoding`
tag and leave a tags-only change on every copied secret.

## Tests

```bash
python -m unittest -v
```

The tests run against fake `aws` and `az` CLIs and check, among other things, that no
value ever reaches the output or a command line.
