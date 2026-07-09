# Complete Kubernetes Cluster Installation Guide

## Prerequisites

### Hardware
- **Host machine (hosting VMs)**: 16 GB RAM, 60 GB+ free disk, VMware Workstation 17+
- **Remote laptop (remote access)**: Tailscale, kubectl

### VMs
- 2 VMs Ubuntu Server 26.04 LTS (resolute)

| VM | vCPU | RAM (initial -> final) | Root disk (initial -> final) | Storage |
|----|------|------------------------|------------------------------|---------|
| k8s-control | 2 | 4 GB | 20 GB (9.8 GB usable) | VM storage path |
| k8s-worker | 2 | 2 GB -> 4 GB | 20 GB -> 40 GB (LVM) | VM storage path |

---

## Step 1 - VM Creation

Create 2 VMs in VMware Workstation:
- OS: Ubuntu 64-bit
- Network: Bridge (not NAT, not Host-Only)
- CPU: 2 vCPU each
- RAM: 4096 MB (k8s-control), 2048 MB (k8s-worker) - increase later
- Disk: 20 GB each, single file
- Storage: VM storage paths

Ubuntu installation (identical on both):
1. Language: English
2. Keyboard: English (US)
3. Network: DHCP (static IP after installation)
4. Proxy/mirror: defaults
5. Storage: Entire disk
6. Profile:
   - Name: admin
   - Server name: k8s-control (or k8s-worker)
   - Username: kube
   - Password: <password>
7. SSH: Install OpenSSH server
8. Snaps: none
9. Reboot

---

## Step 2 - Static IP Configuration

Find the gateway:
```bash
ip route show default
```

Edit netplan (`sudo nano /etc/netplan/00-installer-config.yaml`):

**k8s-control (192.168.1.61):**
```yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    ens33:
      dhcp4: no
      addresses:
        - 192.168.1.61/24
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses: [1.1.1.1, 8.8.8.8]
```

**k8s-worker (192.168.1.62):**
```yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    ens33:
      dhcp4: no
      addresses:
        - 192.168.1.62/24
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses: [1.1.1.1, 8.8.8.8]
```

Apply:
```bash
sudo netplan apply
```

Verify:
```bash
# Verify IP addresses
ip a | grep inet
ping -c 2 192.168.1.62   # from control node
ping -c 2 1.1.1.1
```

---

## Step 3 - System Preparation (both nodes)

```bash
# Disable swap
sudo swapoff -a
sudo sed -i '/ swap / s/^/#/' /etc/fstab

# Kernel modules
cat <<'EOM' | sudo tee /etc/modules-load.d/k8s.conf
overlay
br_netfilter
EOM
sudo modprobe overlay
sudo modprobe br_netfilter

# sysctl parameters
cat <<'EOM' | sudo tee /etc/sysctl.d/k8s.conf
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
EOM
sudo sysctl --system
```

---

## Step 4 - Container Installation (both nodes)

```bash
# Update packages and install containerd
sudo apt update
sudo apt install -y containerd
# Configure containerd with systemd cgroup
sudo mkdir -p /etc/containerd
containerd config default | sudo tee /etc/containerd/config.toml >/dev/null
sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
# Restart and enable containerd
sudo systemctl restart containerd
sudo systemctl enable containerd
```

**Important:** On k8s-worker, containerd is NOT pre-installed. The `apt install -y containerd` step is essential before `kubeadm join`.

---

## Step 5 - Kubernetes Tools Installation (both nodes)

```bash
# Add official Kubernetes repository
sudo mkdir -p -m 755 /etc/apt/keyrings
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.28/deb/Release.key | \
  sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.28/deb/ /' | \
  sudo tee /etc/apt/sources.list.d/kubernetes.list
# Install kubelet, kubeadm and kubectl
sudo apt update
sudo apt install -y kubelet kubeadm kubectl
# Prevent automatic updates
sudo apt-mark hold kubelet kubeadm kubectl
# Enable kubelet on startup
sudo systemctl enable kubelet
```

---

## Step 6 - Control Plane Initialization (k8s-control)

```bash
# Initialize the Kubernetes control plane
sudo kubeadm init \
  --apiserver-advertise-address=192.168.1.61 \
  --pod-network-cidr=192.168.0.0/16
```

**Output:**
- Token: `<join-token>`
- CA hash: `<ca-cert-hash>`

Configure kubectl:
```bash
# Configure kubectl for current user
mkdir -p $HOME/.kube
sudo cp /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config
```

---

## Step 7 - Calico CNI Installation

```bash
# Install Calico network plugin
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.27.4/manifests/calico.yaml
```

Wait for the node to be Ready (~2 min):
```bash
# Wait for the node to be ready
kubectl wait --for=condition=Ready node/k8s-control --timeout=120s
```

---

## Step 8 - Worker Join

On k8s-control, get the join command:
```bash
# Generate the join command for the worker
kubeadm token create --print-join-command
```

On k8s-worker, execute the command with `sudo`:
```bash
# Join the worker to the cluster
sudo kubeadm join 192.168.1.61:6443 --token <token> --discovery-token-ca-cert-hash sha256:<hash>
```

**Common issue:** If containerd is not running, `kubeadm join` fails with `[ERROR CRI]: container runtime is not running`. Solution: install containerd first (Step 4).

Verify on k8s-control:
```bash
# Check node and pod status
kubectl get nodes -o wide
kubectl get pods -n kube-system
```

---

## Step 9 - Calico VXLAN Fix

Pods on k8s-worker cannot reach the Kubernetes service IP (10.96.0.1) with Calico's default IPIP mode on a single-host multi-VM setup. Solution: switch to VXLAN.

```bash
# Switch Calico to VXLAN mode for multi-VM compatibility
kubectl patch ippool default-ipv4-ippool --type=merge -p \
  '{"spec":{"ipipMode":"Never","vxlanMode":"Always","natOutgoing":true}}'
kubectl delete pod -n kube-system -l k8s-app=calico-node
kubectl delete pod -n kube-system -l k8s-app=kube-proxy --field-selector spec.nodeName=k8s-worker
```

Verify pod-service connectivity:
```bash
# Test pod-service connectivity
kubectl run test-connect --image=busybox:1.28 --restart=Never -- \
  sh -c "wget -qO- --timeout=10 https://10.96.0.1:443/healthz"
# Expected response: "ok" code:0
```

---

## Step 10 - Tailscale Installation

**On each VM:**
```bash
# Install and start Tailscale
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
```
Follow the URL to authenticate with your Tailscale account.

**On host machine (Windows):** Download from https://tailscale.com/download, install, connect.

**On remote laptop:** Same installation.

Verify:
```bash
tailscale status
```

---

## Step 11 - API Server Certificate Regeneration for Tailscale

Add the Tailscale IP as a SAN so that remote `kubectl` works without `--insecure-skip-tls-verify`.

```bash
# Get the Tailscale IP
TAILSCALE_IP=$(tailscale ip -4)
# Regenerate the API certificate with the Tailscale IP
sudo rm /etc/kubernetes/pki/apiserver.{crt,key}
sudo kubeadm init phase certs apiserver --apiserver-cert-extra-sans=$TAILSCALE_IP
# Restart the API server with the new certificate
kubectl -n kube-system delete pod kube-apiserver-k8s-control
kubectl wait --for=condition=Ready pod -n kube-system -l component=kube-apiserver --timeout=60s

# Update kubeconfig with Tailscale IP
sudo sed -i "s/192.168.1.61/$TAILSCALE_IP/g" /etc/kubernetes/admin.conf
cp /etc/kubernetes/admin.conf $HOME/.kube/config
```

---

## Step 12 - Cluster Addons Deployment

```bash
# Clone the repository
cd /root
git clone https://github.com/example-org/kubernetes-infrastructure.git
cd kubernetes-infrastructure

# Namespaces, RBAC, NetworkPolicies
kubectl apply -f kubernetes/namespace.yaml

# ConfigMap
kubectl apply -f kubernetes/configmap-app.yaml

# PostgreSQL (replace the password first)
POSTGRES_PASS=$(openssl rand -base64 18)
sed -i "s/change-me-before-apply/$POSTGRES_PASS/" kubernetes/postgres-statefulset.yaml
kubectl apply -f kubernetes/postgres-statefulset.yaml

# metrics-server (prerequisite for HPA)
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml

# Rancher local-path-provisioner (default StorageClass)
kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.28/deploy/local-path-storage.yaml
kubectl annotate storageclass local-path storageclass.kubernetes.io/is-default-class=true

# nginx deployment + service + HPA
kubectl apply -f kubernetes/deployments/nginx-deployment.yaml
```

---

## Step 13 - Helm and Ingress Controller Installation

```bash
# Install Helm
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# Add ingress-nginx repository
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo update

# Install NGINX Ingress Controller
helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
  -n ingress-nginx --create-namespace

# Switch service from LoadBalancer to NodePort (bare-metal)
kubectl patch svc -n ingress-nginx ingress-nginx-controller -p \
  '{"spec":{"type":"NodePort"}}'
```

---

## Step 14 - TLS Certificate Creation and Ingress Application

```bash
# Generate a self-signed TLS certificate
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /tmp/k8s-local-key.pem -out /tmp/k8s-local-cert.pem \
  -subj "/CN=k8s.local/O=k8s-local"
# Create a TLS secret in the cluster
kubectl create secret tls k8s-local-selfsigned-tls \
  -n production --key=/tmp/k8s-local-key.pem --cert=/tmp/k8s-local-cert.pem

# Apply the Ingress resource
kubectl apply -f kubernetes/ingress.yaml
```

---

## Step 15 - Monitoring Stack Deployment

```bash
# Prometheus + Alertmanager + kube-state-metrics + node-exporter
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install kps prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --values ./.helm-values/prometheus-values.yaml

# Apply custom alert rules
kubectl apply -f monitoring/prometheus-rules.yaml

# Standalone Grafana
kubectl create secret generic grafana-admin-secret \
  -n monitoring \
  --from-literal=admin-user=admin \
  --from-literal=admin-password=$(openssl rand -base64 18)

helm repo add grafana https://grafana.github.io/helm-charts
helm repo update
helm upgrade --install grafana grafana/grafana \
  --namespace monitoring \
  --values ./.helm-values/grafana-values.yaml
```

---

## Step 16 - NetworkPolicy Configuration for Ingress

The `default-deny-ingress` policy in the production namespace blocks all incoming traffic, including traffic from the ingress controller. Create an allow rule:

```bash
# Allow traffic from the ingress controller
kubectl apply -f kubernetes/networkpolicy-allow-ingress.yaml
```

---

## Step 17 - Final Verification

```bash
# Display cluster status
kubectl get nodes -o wide
kubectl get pods -A -o wide | grep -v kube-system
kubectl get ingress -n production
kubectl get hpa -n production

# Test Ingress via NodePort
curl -k https://192.168.1.62:30635/ -H "Host: k8s.local"

# Get Grafana password
kubectl get secret grafana-admin-secret -n monitoring \
  -o jsonpath='{.data.admin-password}' | base64 -d

# Check storage
kubectl get pvc -A
```

---

## Step 18 - Post-Installation Adjustments

### Increase worker RAM (2 GB -> 4 GB)
In VMware: modify VM settings, increase RAM, reboot.

### Increase worker disk (20 GB -> 40 GB)
1. Add a 20 GB disk in VMware
2. On the worker:
```bash
# Extend the LVM volume with the new disk
sudo pvcreate /dev/sdb
sudo vgextend ubuntu-vg /dev/sdb
sudo lvextend -l +100%FREE /dev/ubuntu-vg/ubuntu-lv
sudo resize2fs /dev/ubuntu-vg/ubuntu-lv
```

### Control plane RAM
Control plane RAM stayed at 4 GB (upgrade to 8 GB was not necessary for current load).

### Remove control plane taint (if necessary)
```bash
# Allow workloads on the control plane
kubectl taint nodes k8s-control node-role.kubernetes.io/control-plane:NoSchedule-
```

---

## Step 19 - Remote Access (from remote laptop)

```bash
# Copy kubeconfig from control node (via Tailscale)
scp root@100.88.40.106:~/kubernetes-infrastructure/kubeconfig ~/.kube/config

# Verify
kubectl get nodes -o wide

# SSH access
ssh kube@100.88.40.106
```

---

## Issue Resolution Summary

| Issue | Resolution |
|-------|------------|
| `kubeadm join` failed - CRI not running | Install containerd first (`apt install -y containerd`) |
| Pods on worker cannot reach `10.96.0.1` | Patch Calico IPIP -> VXLAN |
| Ingress returns 504 | NetworkPolicy `default-deny-ingress` blocks Ingress; add `allow-ingress-to-nginx` |
| Worker out of memory | Increase RAM from 2 GB to 4 GB in VMware |
| Worker disk at 73% | Add 20 GB disk + LVM extension |
| Swap reactivates on boot | Check fstab for duplicate `swap` line |
| Token expired | `kubeadm token create --print-join-command` |
| Remote kubectl TLS error | Regenerate API server certificate with Tailscale SAN |
