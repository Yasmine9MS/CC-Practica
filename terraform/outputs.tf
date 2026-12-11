output "resource_group_name" {
  value = azurerm_resource_group.main.name
}

output "vm_public_ip" {
  description = "IP pública de la máquina virtual"
  value       = module.compute.public_ip
}

output "vm_name" {
  value = module.compute.vm_name
}

output "storage_disk_id" {
  value = module.storage.disk_id
}
