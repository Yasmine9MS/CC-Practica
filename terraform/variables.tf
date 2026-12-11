variable "subscription_id" {
  description = "Identificador de la suscripción de Azure"
  type        = string
}

variable "location" {
  description = "Región de Azure"
  type        = string
  default     = "francecentral"
}

variable "resource_group_name" {
  description = "Grupo de recursos de la aplicación"
  type        = string
  default     = "rg-cryptosim"
}

variable "vm_size" {
  description = "Tamaño de la máquina virtual"
  type        = string
  default     = "Standard_B2ls_v2"
}

variable "admin_username" {
  description = "Usuario administrador de Linux"
  type        = string
  default     = "azureuser"
}

variable "ssh_public_key" {
  description = "Clave pública SSH"
  type        = string
}

variable "admin_source_cidr" {
  description = "IP pública autorizada para SSH"
  type        = string
}
