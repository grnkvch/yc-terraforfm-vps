output "gateway_url" {
  description = "Public API Gateway URL."
  value       = "https://${yandex_api_gateway.this.domain}"
}

output "vm_private_ip" {
  description = "Private VM IP reached by API Gateway."
  value       = local.vm_private_ip
}

output "vm_public_ip" {
  description = "Public VM IP, only present when enable_public_ssh is true."
  value       = try(yandex_compute_instance.vps.network_interface[0].nat_ip_address, null)
}

output "ssh_command" {
  description = "SSH command for the VM, only useful when public SSH is enabled."
  value       = var.enable_public_ssh ? "ssh ${var.ssh_user}@${yandex_compute_instance.vps.network_interface[0].nat_ip_address}" : null
}

output "api_backend_port" {
  description = "Private VM port used by API Gateway."
  value       = var.api_backend_port
}
