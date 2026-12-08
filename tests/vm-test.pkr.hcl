# The base VM for scripts/vm-test, built once and kept. It is the vendor's
# vanilla macOS image with a bigger disk. The image's own disk has 50 GB and
# keeps the recovery partition behind the system container, so the container
# cannot grow in place. The vendor's Packer plugin deletes that partition from
# the disk file, then grows the container over ssh (packer-plugin-tart,
# builder/tart/recoverypartition/delete.go and step_disk_resize.go).
#
# scripts/vm-test passes every value. The account and password come from its
# PKR_VAR_ environment variables, so they appear in no command line.

packer {
  required_plugins {
    tart = {
      version = "= 1.21.0"
      source  = "github.com/cirruslabs/tart"
    }
  }
}

variable "image" {
  type = string
}

variable "name" {
  type = string
}

variable "disk_size_gb" {
  type = number
}

variable "username" {
  type = string
}

variable "password" {
  type      = string
  sensitive = true
}

source "tart-cli" "base" {
  vm_base_name       = var.image
  vm_name            = var.name
  cpu_count          = 4
  memory_gb          = 8
  disk_size_gb       = var.disk_size_gb
  recovery_partition = "delete"
  headless           = true
  ssh_username       = var.username
  ssh_password       = var.password
  ssh_timeout        = "300s"
}

build {
  sources = ["source.tart-cli.base"]

  # Shows in the log that the system container got the space.
  provisioner "shell" {
    inline = ["df -h /"]
  }
}
