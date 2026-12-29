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
    storage_account_name = "ccstate202177students"
    container_name       = "tfstate"
    key                  = "cryptosim.tfstate"

    subscription_id = "c0b3e2e9-c8d5-4f1d-b19c-341cfcf94ae0"
    tenant_id       = "562c5992-4edc-46af-9b68-63c3d073f88f"

    use_azuread_auth = true
    use_cli          = true
  }
}
