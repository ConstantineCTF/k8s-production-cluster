# Variables vSphere/VMware
variable "vsphere_server" {
  description = "Adresse du serveur vCenter/vSphere"
  type        = string
}

variable "vsphere_user" {
  description = "Utilisateur vSphere"
  type        = string
}

variable "vsphere_password" {
  description = "Mot de passe vSphere"
  type        = string
  sensitive   = true
}

variable "datacenter_name" {
  description = "Nom du datacenter vSphere"
  type        = string
}

variable "resource_pool" {
  description = "Nom du resource pool cible"
  type        = string
}

variable "datastore_name" {
  description = "Nom du datastore pour les VMs"
  type        = string
}

variable "network_name" {
  description = "Nom du réseau principal vSphere"
  type        = string
}

variable "vm_network" {
  description = "Nom logique du réseau VM invité"
  type        = string
  default     = "k8s-network"
}

variable "template_name" {
  description = "Nom du template VM source"
  type        = string
}

# Variables sizing des VMs
variable "control_plane_cpu" {
  description = "Nombre de vCPU pour le nœud control-plane"
  type        = number
  default     = 2
}

variable "control_plane_memory" {
  description = "Mémoire (MB) du control-plane"
  type        = number
  default     = 4096
}

variable "control_plane_disk_gb" {
  description = "Taille disque (GB) du control-plane"
  type        = number
  default     = 40
}

variable "worker_cpu" {
  description = "Nombre de vCPU par worker"
  type        = number
  default     = 2
}

variable "worker_memory" {
  description = "Mémoire (MB) par worker"
  type        = number
  default     = 4096
}

variable "worker_disk_gb" {
  description = "Taille disque (GB) par worker"
  type        = number
  default     = 40
}

# Variables cluster
variable "control_plane_ip" {
  description = "Adresse IP du nœud control-plane"
  type        = string
}

variable "worker_ips" {
  description = "Liste des adresses IP des nœuds workers"
  type        = list(string)
}
