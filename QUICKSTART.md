# Quick Start

Prerequisites: `kubectl` v1.28+, `helm` v3+, Tailscale access to the control node.

## Accessing VMs via Tailscale (SSH)

Each VM has Tailscale installed and has its own Tailscale IP. From any device connected to the same Tailscale account:

```bash
# SSH to control node
ssh root@100.88.40.106

# SSH to worker node
ssh root@100.82.121.78

# Copy kubeconfig
scp root@100.88.40.106:~/kubernetes-infrastructure/kubeconfig ~/.kube/config

# Verify cluster access
kubectl get nodes -o wide
```

> **Note**: If the device is not on the same local network as the VMs, **Tailscale is required**. LAN IPs (192.168.1.x) are only accessible from the home network. Tailscale IPs (100.x.x.x) work from anywhere.

## Accessing Web Interfaces from a Browser

To access services from a browser, add these entries to the **hosts** file on your system.

### On Windows (administrator required)

```powershell
# Add local DNS entries
Add-Content -Path "C:\Windows\System32\drivers\etc\hosts" -Value "`r`n192.168.1.61 k8s.local`r`n192.168.1.61 grafana.k8s.local"

# Flush DNS cache
ipconfig /flushdns
```

### On Linux / macOS

```bash
sudo sh -c 'echo "192.168.1.61 k8s.local" >> /etc/hosts'
sudo sh -c 'echo "192.168.1.61 grafana.k8s.local" >> /etc/hosts'
```

### Accessible URLs

| URL | Service |
|-----|---------|
| `https://k8s.local:30635` (check port) | nginx welcome page (Ingress test) |
| `https://grafana.k8s.local:30635` (check port) | Grafana interface |

> Accept the self-signed certificate warning (normal in development).

## Quick Verification

```bash
# Check cluster status and test ingress
kubectl get nodes -o wide
kubectl get pods -A | grep -v kube-system
kubectl get ingress -n production
kubectl get hpa -n production
curl -k https://192.168.1.61:30635/ -H "Host: k8s.local"
```

## Grafana

```bash
# Admin password (if ever reset via CLI, the password is "admin")
kubectl get secret grafana-admin-secret -n monitoring \
  -o jsonpath='{.data.admin-password}' | base64 -d

# Port-forward
kubectl port-forward -n monitoring svc/grafana 3000:80
# http://localhost:3000
```

## Complete Documentation

| Document | Content |
|----------|---------|
| [SETUP.md](./SETUP.md) | Complete installation guide |
| [ARCHITECTURE.md](./ARCHITECTURE.md) | Architecture and decisions |
| [docs/01-preparation-vms.md](./docs/01-preparation-vms.md) | VM creation |
| [docs/02-kubernetes-setup.md](./docs/02-kubernetes-setup.md) | K8s installation |
| [docs/03-monitoring.md](./docs/03-monitoring.md) | Prometheus/Grafana |
| [docs/04-workloads.md](./docs/04-workloads.md) | Workload deployment |
| [docs/05-testing.md](./docs/05-testing.md) | Tests and validation |
| [docs/06-setup-log.md](./docs/06-setup-log.md) | Complete command log |
| [TROUBLESHOOTING.md](./TROUBLESHOOTING.md) | Troubleshooting guide |
