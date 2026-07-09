# Note: Ce fichier Terraform n est pas utilise dans la configuration actuelle.
# Le cluster tourne sur VMware Workstation (MSI GL63) avec des VMs creees manuellement.
# Ce fichier est conserve comme reference pour une eventuelle migration vers vSphere.
# Voir ./terraform/README.md pour plus de details.

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    vsphere = {
      source  = "hashicorp/vsphere"
      version = "~> 2.6"
    }
  }
}

# Variables d exemple (a adapter dans terraform.tfvars)
variable "vsphere_server" {
  type        = string
  description = "Adresse du vCenter/ESXi"
}

variable "vsphere_user" {
  type        = string
  description = "Utilisateur vSphere"
}

variable "vsphere_password" {
  type        = string
  sensitive   = true
  description = "Mot de passe vSphere"
}

output "documentation_note" {
  value = "Template Terraform pour vSphere. Non utilise dans le setup actuel (VMware Workstation)."
}
