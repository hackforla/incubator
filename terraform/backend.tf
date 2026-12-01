terraform {
  # Pins major and minor; patch releases are still picked up. A two-part
  # constraint like "~> 1.12" allows every 1.x, which is how CI drifted from
  # 1.12 to 1.16 unnoticed. The dflook plan/apply actions resolve this to the
  # latest matching release, so this line alone chooses the CI Terraform version.
  required_version = "~> 1.16.0"
  # Locking config lives in terraform/prod.backend.tfvars (use_lockfile).
  backend "s3" {
  }
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.64.0"
    }
    postgresql = {
      source  = "cyrilgdn/postgresql"
      version = "1.25.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.15.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.10.0"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.14.0"
    }
    # Waits for a fresh Azure role assignment to take effect (platform/azure-database.tf).
    time = {
      source  = "hashicorp/time"
      version = "~> 0.14.0"
    }
  }
}

provider "postgresql" {
  host            = var.pghost
  port            = 5432
  database        = "postgres"
  username        = var.pguser
  password        = var.pgpassword
  sslmode         = "require"
  connect_timeout = 15
  # Keep this false. With it, the provider takes role passwords from state instead of
  # reading pg_shadow, which is what lets the read-only terraform_plan login refresh
  # roles at all.
  #
  # terraform_plan is created by hand, not in Terraform, and has no privileges at all.
  # Everything the provider reads during a refresh is a catalog any login can read
  # (pg_roles, pg_database, pg_extension, and the ACLs in pg_class and pg_namespace).
  # Grant and extension refreshes also connect to each project database, through the
  # CONNECT privilege PostgreSQL gives PUBLIC by default; revoking that from a database
  # breaks the login. See hackforla/incubator#209.
  superuser = false
}

# The shared Azure PostgreSQL server (platform/azure-database.tf). Projects move their
# databases, roles and grants to this alias one at a time, in their cutovers; until then
# nothing uses it, and Terraform doesn't connect.
#
# CI needs no secret for it: it connects as the admin, whose password Terraform generated
# and holds in state. Contributors running plan locally set azure_pguser and
# azure_pgpassword to the read-only terraform_plan login, from the same terraform.tfvars
# as the RDS one.
provider "postgresql" {
  alias           = "azure"
  host            = module.platform.azure_postgres_fqdn
  port            = 5432
  database        = "postgres"
  username        = coalesce(var.azure_pguser, module.platform.azure_postgres_admin_login)
  password        = coalesce(var.azure_pgpassword, module.platform.azure_postgres_admin_password)
  sslmode         = "require"
  connect_timeout = 15
  # Azure's admin is not a superuser, and the reason above for terraform_plan applies here
  # too.
  superuser = false
}

provider "aws" {
  default_tags {
    tags = {
      managed-by = "terraform-incubator"
    }
  }
}

# Azure. Tenant, subscription and identity come from the environment: in CI the
# workflows set ARM_USE_OIDC, ARM_CLIENT_ID, ARM_TENANT_ID and ARM_SUBSCRIPTION_ID, as
# the incubator-tf-plan / incubator-tf-apply identities that hackforla/devops-security
# creates; locally the providers fall back to `az login`, which a local plan now needs.
#
# Tagging: azurerm has no default_tags (hashicorp/terraform-provider-azurerm#13776), so
# every taggable azurerm resource sets `tags = local.azure_tags`, merged with anything
# else it needs. azapi does have default_tags, but a resource's own `tags` REPLACE them
# rather than merging, so an azapi resource that sets tags must include
# local.azure_tags too. The plan workflow fails any create or update of a taggable Azure
# resource without managed-by (.github/scripts/check-azure-tags.py).
provider "azurerm" {
  features {}
  # incubator-tf-plan is Reader and cannot register resource providers, which azurerm
  # otherwise tries to do when it starts. Register any new provider by hand.
  resource_provider_registrations = "none"
}

provider "azuread" {}

provider "azapi" {
  default_tags = local.azure_tags
}

locals {
  azure_tags = {
    managed-by = "terraform-incubator"
  }
}
