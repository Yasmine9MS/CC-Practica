terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }

  backend "azurerm" {
    resource_group_name  = "rg-cc-terraform-state"
    storage_account_name = "ccstate202177"
    container_name       = "tfstate"
    key                  = "cryptosim.tfstate"

    use_azuread_auth = true
    use_cli          = true
  }
}
