variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "disk_name" {
  type = string
}

variable "disk_size_gb" {
  type    = number
  default = 32
}
