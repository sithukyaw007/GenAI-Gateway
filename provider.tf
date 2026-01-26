# Setup providers
terraform {
  required_providers {
    azapi = {
      source  = "azure/azapi"
      version = "~> 2.5"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.37"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.13"
    }
  }

  required_version = ">= 1.6.3, < 2.0.0"

  # Uncomment and configure for remote state storage
  # backend "azurerm" {
  #   resource_group_name  = "tfstate-rg"
  #   storage_account_name = "tfstatestorage"
  #   container_name       = "tfstate"
  #   key                  = "terraform.tfstate"
  #   use_azuread_auth     = true
  # }
}

# Default Azure provider for resource deployment
provider "azurerm" {
  subscription_id     = var.subscription_id_resources
  storage_use_azuread = true

  features {
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}

# Azure API provider for resources not yet supported by azurerm
provider "azapi" {
  # Inherits authentication from azurerm provider by default
}

# Aliased provider for DNS resources in a separate subscription
provider "azurerm" {
  alias               = "dns_subscription"
  subscription_id     = var.subscription_id_dns
  storage_use_azuread = true

  features {}
}