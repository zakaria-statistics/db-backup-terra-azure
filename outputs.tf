output "vm_public_ip" {
  value = azurerm_public_ip.pip.ip_address
}

output "ssh_command" {
  value       = "ssh ${var.admin_username}@${azurerm_public_ip.pip.ip_address}"
  description = "SSH into the VM"
}

output "check_postgres_cmd" {
  value       = "sudo -u postgres psql -c 'SELECT version();'"
  description = "Run this after SSH to verify PostgreSQL is running"
}
