
resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.location

  tags = {
    project     = "CryptoSim"
    environment = "academic"
    managed_by  = "Terraform"
  }
}

module "network" {
  source = "./modules/network"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  vnet_name           = "vnet-cryptosim"
}

module "security" {
  source = "./modules/security"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  nsg_name            = "nsg-cryptosim"
  subnet_id           = module.network.public_subnet_id
  admin_source_cidr   = var.admin_source_cidr
}

module "storage" {
  source = "./modules/storage"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  disk_name           = "disk-cryptosim-data"
  disk_size_gb        = 32
}

module "compute" {
  source = "./modules/compute"

  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  vm_name             = "vm-cryptosim"
  vm_size             = var.vm_size
  admin_username      = var.admin_username
  ssh_public_key      = var.ssh_public_key
  subnet_id           = module.network.public_subnet_id
  disk_id             = module.storage.disk_id
}
