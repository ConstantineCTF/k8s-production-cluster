output "control_plane_ip" {
  description = "Control-plane node IP address"
  value       = var.control_plane_ip
}

output "worker_ips" {
  description = "List of worker node IP addresses"
  value       = var.worker_ips
}

output "kubeconfig_path" {
  description = "Expected local path of the admin kubeconfig file"
  value       = "~/.kube/config"
}

output "cluster_status" {
  description = "Logical state of the cluster according to Terraform inventory"
  value       = "Provisioned - ready for kubeadm"
}
