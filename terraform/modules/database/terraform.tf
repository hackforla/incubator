terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
    azurerm = {
      source = "hashicorp/azurerm"
    }
    postgresql = {
      source                = "cyrilgdn/postgresql"
      version               = "1.25.0"
      configuration_aliases = [postgresql.azure]
    }
  }
}
