terraform {
  required_providers {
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
