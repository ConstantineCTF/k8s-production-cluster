output "control_plane_ip" {
  description = "Adresse IP du nœud control-plane"
  value       = var.control_plane_ip
}

output "worker_ips" {
  description = "Liste des adresses IP des nœuds workers"
  value       = var.worker_ips
}

output "kubeconfig_path" {
  description = "Chemin local attendu du fichier kubeconfig administrateur"
  value       = "~/.kube/config"
}

output "cluster_status" {
  description = "État logique du cluster selon l'inventaire Terraform"
  value       = "Provisionné - prêt pour kubeadm"
}
