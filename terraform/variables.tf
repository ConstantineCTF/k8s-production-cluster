# vSphere/VMware variables
variable "vsphere_server" {
  description = "vCenter/vSphere server address"
  type        = string
}

variable "vsphere_user" {
  description = "vSphere user"
  type        = string
}

variable "vsphere_password" {
  description = "vSphere password"
  type        = string
  sensitive   = true
}

variable "datacenter_name" {
  description = "vSphere datacenter name"
  type        = string
}

variable "resource_pool" {
  description = "Target resource pool name"
  type        = string
}

variable "datastore_name" {
  description = "Datastore name for VMs"
  type        = string
}

variable "network_name" {
  description = "vSphere primary network name"
  type        = string
}

variable "vm_network" {
  description = "Guest VM network logical name"
  type        = string
  default     = "k8s-network"
}

variable "template_name" {
  description = "Source VM template name"
  type        = string
}

# VM sizing variables
variable "control_plane_cpu" {
  description = "Number of vCPUs for the control-plane node"
  type        = number
  default     = 2
}

variable "control_plane_memory" {
  description = "Control-plane memory (MB)"
  type        = number
  default     = 4096
}

variable "control_plane_disk_gb" {
  description = "Control-plane disk size (GB)"
  type        = number
  default     = 40
}

variable "worker_cpu" {
  description = "Number of vCPUs per worker"
  type        = number
  default     = 2
}

variable "worker_memory" {
  description = "Memory (MB) per worker"
  type        = number
  default     = 4096
}

variable "worker_disk_gb" {
  description = "Disk size (GB) per worker"
  type        = number
  default     = 40
}

# Variables cluster
variable "control_plane_ip" {
  description = "Control-plane node IP address"
  type        = string
}

variable "worker_ips" {
  description = "List of worker node IP addresses"
  type        = list(string)
}
