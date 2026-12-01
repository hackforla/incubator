## Overview
This repository contains all the necessary modules needed to create AWS resources used by Hack for LA's projects.

Learn more at the [incubator wiki](https://github.com/hackforla/incubator/wiki)

## Running `terraform plan` locally

A plan has to connect to the shared database, so it needs a database login as well as AWS access. Contributors use `terraform_plan`, a login that can read everything a plan needs and change nothing.

**This login is for `terraform plan` only.** `terraform apply` is not available to contributors. Changes are applied by CI when a pull request merges.

1. Get AWS access to the incubator account (`035866691871`) through your IAM user. This README does not cover it.
2. Sign in to Azure with `az login`, as an account in the Hack for LA tenant. The Azure providers sign in as soon as Terraform starts, so without it a plan fails with `Please run 'az login'`.
3. Install Terraform 1.16.x. `terraform/backend.tf` pins `~> 1.16.0`, and other versions won't initialise against the state.
4. Download `terraform.tfvars` from the `DevOps CoP` vault in 1Password and save it in the `terraform/` directory. Terraform loads that file automatically, so there is no flag to pass and nothing to export. It is gitignored. [`terraform/terraform.tfvars.example`](terraform/terraform.tfvars.example) shows what it contains. It holds the read-only `terraform_plan` login for both database servers: the RDS one (`pguser`/`pgpassword`) and the shared Azure PostgreSQL server (`azure_pguser`/`azure_pgpassword`).
5. From `terraform/`, run:

   ```bash
   terraform init -backend-config=prod.backend.tfvars
   terraform plan
   ```

On `main`, the plan should report no changes.

> **If you also have the master password:** values in `terraform.tfvars` override `TF_VAR_*` environment variables. With that file in `terraform/`, Terraform connects as `terraform_plan` even if you have exported `TF_VAR_pgpassword`. Move the file aside when you need the master login.
