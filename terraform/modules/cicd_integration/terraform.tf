terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
    azurerm = {
      source = "hashicorp/azurerm"
    }
    # Not in the hashicorp namespace, so it has to be declared here or Terraform looks for
    # hashicorp/azapi.
    azapi = {
      source = "Azure/azapi"
    }
  }
}
