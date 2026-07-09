# Recherche du datacenter cible
data "vsphere_datacenter" "dc" {
  name = var.datacenter_name
}

# Recherche du datastore de stockage
data "vsphere_datastore" "datastore" {
  name          = var.datastore_name
  datacenter_id = data.vsphere_datacenter.dc.id
}

# Recherche du réseau vSphere
data "vsphere_network" "network" {
  name          = var.network_name
  datacenter_id = data.vsphere_datacenter.dc.id
}

# Recherche du resource pool
data "vsphere_resource_pool" "pool" {
  name          = var.resource_pool
  datacenter_id = data.vsphere_datacenter.dc.id
}

# Recherche du template VM source
data "vsphere_virtual_machine" "template" {
  name          = var.template_name
  datacenter_id = data.vsphere_datacenter.dc.id
}

# VM control-plane Kubernetes
resource "vsphere_virtual_machine" "control_plane" {
  name             = "k8s-control-plane"
  resource_pool_id = data.vsphere_resource_pool.pool.id
  datastore_id     = data.vsphere_datastore.datastore.id

  num_cpus = var.control_plane_cpu
  memory   = var.control_plane_memory
  guest_id = data.vsphere_virtual_machine.template.guest_id

  network_interface {
    network_id   = data.vsphere_network.network.id
    adapter_type = data.vsphere_virtual_machine.template.network_interface_types[0]
  }

  disk {
    label            = "disk0"
    size             = var.control_plane_disk_gb
    thin_provisioned = true
  }

  clone {
    template_uuid = data.vsphere_virtual_machine.template.id
  }
}

# VMs workers Kubernetes (créées à partir de la liste worker_ips)
resource "vsphere_virtual_machine" "worker" {
  count            = length(var.worker_ips)
  name             = "k8s-worker-${count.index + 1}"
  resource_pool_id = data.vsphere_resource_pool.pool.id
  datastore_id     = data.vsphere_datastore.datastore.id

  num_cpus = var.worker_cpu
  memory   = var.worker_memory
  guest_id = data.vsphere_virtual_machine.template.guest_id

  network_interface {
    network_id   = data.vsphere_network.network.id
    adapter_type = data.vsphere_virtual_machine.template.network_interface_types[0]
  }

  disk {
    label            = "disk0"
    size             = var.worker_disk_gb
    thin_provisioned = true
  }

  clone {
    template_uuid = data.vsphere_virtual_machine.template.id
  }
}

# Snapshot initial optionnel pour rollback rapide
resource "vsphere_virtual_machine_snapshot" "control_plane_initial" {
  virtual_machine_uuid = vsphere_virtual_machine.control_plane.uuid
  snapshot_name        = "initial-k8s-control-plane"
  description          = "Snapshot initial avant configuration kubeadm"
  memory               = false
  quiesce              = false
}
