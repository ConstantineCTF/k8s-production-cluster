# Note: This Terraform file is not used in the current setup.
# The cluster runs on dedicated servers with manually created VMs.
# Kept as a reference for a potential migration to vSphere.
# See ./terraform/README.md for details.

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    vsphere = {
      source  = "hashicorp/vsphere"
      version = "~> 2.6"
    }
  }
}

# Example variables (adjust in terraform.tfvars)
variable "vsphere_server" {
  type        = string
  description = "vCenter/ESXi address"
}

variable "vsphere_user" {
  type        = string
  description = "vSphere username"
}

variable "vsphere_password" {
  type        = string
  sensitive   = true
  description = "vSphere password"
}

output "documentation_note" {
  value = "Terraform template for vSphere. Not used in the current setup."
}
