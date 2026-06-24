variable "name" {
  description = "Resource name prefix. Keep it DNS-label friendly."
  type        = string
  default     = "yc-vps"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}[a-z0-9]$", var.name))
    error_message = "Use 3-32 lowercase letters, digits and dashes, starting with a letter and ending with a letter or digit."
  }
}

variable "vm_zone" {
  description = "Zone where the VM is created. API Gateway still requires subnets in every ru-central1 zone."
  type        = string
  default     = "ru-central1-a"

  validation {
    condition     = contains(["ru-central1-a", "ru-central1-b", "ru-central1-d"], var.vm_zone)
    error_message = "vm_zone must be one of ru-central1-a, ru-central1-b, ru-central1-d."
  }
}

variable "image_family" {
  description = "Public image family from standard-images."
  type        = string
  default     = "ubuntu-2404-lts"
}

variable "platform_id" {
  description = "Compute platform."
  type        = string
  default     = "standard-v4a"
}

variable "vm_cores" {
  description = "VM CPU cores."
  type        = number
  default     = 2
}

variable "vm_memory_gb" {
  description = "VM memory in GB."
  type        = number
  default     = 8
}

variable "vm_core_fraction" {
  description = "Baseline CPU performance percentage."
  type        = number
  default     = 100
}

variable "boot_disk_size_gb" {
  description = "Boot disk size in GB."
  type        = number
  default     = 20
}

variable "boot_disk_type" {
  description = "Boot disk type."
  type        = string
  default     = "network-ssd"
}

variable "preemptible" {
  description = "Use a cheaper preemptible VM."
  type        = bool
  default     = true
}

variable "ssh_user" {
  description = "Linux user for SSH metadata."
  type        = string
  default     = "ubuntu"
}

variable "ssh_public_key" {
  description = "SSH public key for VM access. Can be set in terraform.tfvars, TF_VAR_ssh_public_key, or Makefile SSH_PUBLIC_KEY."
  type        = string
  default     = ""
}

variable "enable_public_ssh" {
  description = "Attach an ephemeral public NAT IP to the VM for SSH."
  type        = bool
  default     = true
}

variable "ssh_cidr_blocks" {
  description = "CIDR allowlist for public SSH. Tighten this to your public IP for production use."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "api_backend_port" {
  description = "Private VM port where API Gateway forwards HTTP traffic."
  type        = number
  default     = 8080

  validation {
    condition     = var.api_backend_port >= 1 && var.api_backend_port <= 65535
    error_message = "api_backend_port must be between 1 and 65535."
  }
}

variable "gateway_timeout_seconds" {
  description = "API Gateway overall execution timeout in seconds."
  type        = string
  default     = "30"
}

variable "gateway_connect_timeout_seconds" {
  description = "API Gateway HTTP backend connect timeout in seconds."
  type        = number
  default     = 1
}

variable "gateway_read_timeout_seconds" {
  description = "API Gateway HTTP backend read timeout in seconds."
  type        = number
  default     = 10
}
