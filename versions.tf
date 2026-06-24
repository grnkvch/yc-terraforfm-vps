terraform {
  required_version = ">= 1.5.0"

  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "~> 0.150.0"
    }
  }
}

provider "yandex" {
  zone = var.vm_zone
}
