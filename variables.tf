variable "subscription_id" {
  type = string
}

variable "client_id" {
  type = string
}

variable "client_secret" {
  type      = string
  sensitive = true
}

variable "tenant_id" {
  type = string
}

variable "resource_group" {
  description = "The resource group to deploy into"
}

variable "location" {
  description = "The Azure region to deploy into"
}
variable "prefix" { default = "pg-db" }

variable "vnet_cidr" { default = "10.50.0.0/16" }
variable "subnet_cidr" { default = "10.50.1.0/24" }

variable "admin_username" { default = "azureuser" }

variable "vm_size" { default = "Standard_B2s" }
variable "data_disk_size_gb" { default = 32 }


variable "allowed_cidrs" {
  description = "CIDR ranges allowed to SSH (and optionally DB)"
  type        = list(string)
}

