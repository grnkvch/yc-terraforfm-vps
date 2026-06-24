locals {
  labels = {
    project = var.name
    managed = "terraform"
  }

  subnets = {
    "ru-central1-a" = "10.10.1.0/24"
    "ru-central1-b" = "10.10.2.0/24"
    "ru-central1-d" = "10.10.3.0/24"
  }

  vm_private_ip = yandex_compute_instance.vps.network_interface[0].ip_address
}

data "yandex_compute_image" "ubuntu" {
  family = var.image_family
}

resource "yandex_vpc_network" "this" {
  name        = "${var.name}-net"
  description = "Private network for ${var.name}"
  labels      = local.labels
}

resource "yandex_vpc_gateway" "egress" {
  name        = "${var.name}-egress"
  description = "Shared egress NAT for private VM package installation"
  labels      = local.labels

  shared_egress_gateway {}
}

resource "yandex_vpc_route_table" "egress" {
  name       = "${var.name}-egress"
  network_id = yandex_vpc_network.this.id
  labels     = local.labels

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.egress.id
  }
}

resource "yandex_vpc_subnet" "this" {
  for_each = local.subnets

  name           = "${var.name}-${each.key}"
  zone           = each.key
  network_id     = yandex_vpc_network.this.id
  route_table_id = yandex_vpc_route_table.egress.id
  v4_cidr_blocks = [each.value]
  labels         = local.labels
}

resource "yandex_vpc_security_group" "vps" {
  name        = "${var.name}-vps"
  description = "Allow API Gateway HTTP and public SSH to the VM"
  network_id  = yandex_vpc_network.this.id
  labels      = local.labels

  ingress {
    description    = "HTTP from API Gateway VPC service addresses"
    protocol       = "TCP"
    port           = var.api_backend_port
    v4_cidr_blocks = ["198.19.0.0/16"]
  }

  dynamic "ingress" {
    for_each = var.enable_public_ssh && length(var.ssh_cidr_blocks) > 0 ? [1] : []

    content {
      description    = "Emergency SSH from trusted CIDRs"
      protocol       = "TCP"
      port           = 22
      v4_cidr_blocks = var.ssh_cidr_blocks
    }
  }

  egress {
    description    = "Outbound internet via NAT gateway"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "yandex_compute_instance" "vps" {
  name                      = "${var.name}-vm"
  hostname                  = "${var.name}-vm"
  description               = "Private VM exposed through Yandex API Gateway"
  platform_id               = var.platform_id
  zone                      = var.vm_zone
  allow_stopping_for_update = true
  labels                    = local.labels

  resources {
    cores         = var.vm_cores
    memory        = var.vm_memory_gb
    core_fraction = var.vm_core_fraction
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = var.boot_disk_size_gb
      type     = var.boot_disk_type
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.this[var.vm_zone].id
    nat                = var.enable_public_ssh
    security_group_ids = [yandex_vpc_security_group.vps.id]
  }

  metadata = merge(
    {
      user-data = templatefile("${path.module}/cloud-init.yaml.tftpl", {
        name             = var.name
        api_backend_port = var.api_backend_port
      })
    },
    var.ssh_public_key == "" ? {} : {
      ssh-keys = "${var.ssh_user}:${var.ssh_public_key}"
    }
  )

  scheduling_policy {
    preemptible = var.preemptible
  }

  lifecycle {
    ignore_changes = [boot_disk[0].initialize_params[0].image_id]

    precondition {
      condition     = !var.enable_public_ssh || var.ssh_public_key != ""
      error_message = "ssh_public_key is required when enable_public_ssh is true. Set it in terraform.tfvars, TF_VAR_ssh_public_key, or run make up SSH_PUBLIC_KEY='ssh-ed25519 ...'."
    }
  }
}

resource "yandex_api_gateway" "this" {
  name              = "${var.name}-gw"
  description       = "Public API Gateway proxy to private VM ${yandex_compute_instance.vps.name}"
  execution_timeout = var.gateway_timeout_seconds
  labels            = local.labels

  connectivity {
    network_id = yandex_vpc_network.this.id
  }

  spec = <<-YAML
openapi: 3.0.0
info:
  title: ${var.name}
  version: "1.0.0"
paths:
  /:
    x-yc-apigateway-any-method:
      responses:
        "200":
          description: Backend response
      x-yc-apigateway-integration:
        type: http
        url: http://${local.vm_private_ip}:${var.api_backend_port}/
        headers:
          Host: "${local.vm_private_ip}"
          "*": "*"
        query:
          "*": "*"
        timeouts:
          connect: ${var.gateway_connect_timeout_seconds}
          read: ${var.gateway_read_timeout_seconds}
  /{path+}:
    x-yc-apigateway-any-method:
      parameters:
        - name: path
          in: path
          required: false
          schema:
            type: string
      responses:
        "200":
          description: Backend response
      x-yc-apigateway-integration:
        type: http
        url: http://${local.vm_private_ip}:${var.api_backend_port}/{path}
        headers:
          Host: "${local.vm_private_ip}"
          "*": "*"
        query:
          "*": "*"
        omitEmptyHeaders: true
        omitEmptyQueryParameters: true
        timeouts:
          connect: ${var.gateway_connect_timeout_seconds}
          read: ${var.gateway_read_timeout_seconds}
YAML
}
