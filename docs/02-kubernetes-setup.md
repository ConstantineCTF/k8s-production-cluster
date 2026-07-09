# 02 — Detailed Kubernetes Installation

## Versions
- Kubernetes: v1.28.15
- Containerd: 2.2.2
- Calico: 3.27.4 (VXLAN)
- Ubuntu: 26.04 LTS

## System Preparation (both nodes)

```bash
# Disable swap (required by Kubernetes)
sudo swapoff -a
sudo sed -i '/ swap / s/^/#/' /etc/fstab

# Load kernel modules overlay and br_netfilter
cat <<'EOM' | sudo tee /etc/modules-load.d/k8s.conf
overlay
br_netfilter
EOM
sudo modprobe overlay && sudo modprobe br_netfilter

# Configure kernel network parameters
cat <<'EOM' | sudo tee /etc/sysctl.d/k8s.conf
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
EOM
sudo sysctl --system
```

## Containerd

```bash
# Install containerd
sudo apt update && sudo apt install -y containerd
sudo mkdir -p /etc/containerd
# Generate default configuration
containerd config default | sudo tee /etc/containerd/config.toml >/dev/null
# Enable systemd cgroup driver
sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
# Start and enable containerd service
sudo systemctl restart containerd && sudo systemctl enable containerd
```

## Kubernetes Tools

```bash
# Add the official Kubernetes repository
sudo mkdir -p -m 755 /etc/apt/keyrings
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.28/deb/Release.key | \
  sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.28/deb/ /' | \
  sudo tee /etc/apt/sources.list.d/kubernetes.list
# Install kubelet, kubeadm and kubectl
sudo apt update && sudo apt install -y kubelet kubeadm kubectl
# Hold versions (prevent updates)
sudo apt-mark hold kubelet kubeadm kubectl
sudo systemctl enable kubelet
```

## Control Plane Initialization

```bash
# Initialize the control plane
sudo kubeadm init \
  --apiserver-advertise-address=192.168.1.10 \
  --pod-network-cidr=192.168.0.0/16

# Copy kubectl configuration for the current user
mkdir -p $HOME/.kube
sudo cp /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config
```

> **Note:** The CIDR `192.168.0.0/16` overlaps with the node network (`192.168.1.0/24`). In production, use a non-conflicting CIDR (e.g. `10.244.0.0/16`).

## Calico CNI

```bash
# Deploy Calico CNI
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.27.4/manifests/calico.yaml
```

## Worker Join

On the control node, get the token:
```bash
# Generate the join command for the worker
kubeadm token create --print-join-command
```

On the worker, run the output with `sudo`.

## VXLAN Fix (required)

Calico's IPIP mode does not route correctly on a single host with multiple VMs. Switch to VXLAN:

```bash
# Switch Calico to VXLAN mode
kubectl patch ippool default-ipv4-ippool --type=merge -p \
  '{"spec":{"ipipMode":"Never","vxlanMode":"Always","natOutgoing":true}}'
# Restart Calico and kube-proxy pods on the worker
kubectl delete pod -n kube-system -l k8s-app=calico-node
kubectl delete pod -n kube-system -l k8s-app=kube-proxy --field-selector spec.nodeName=k8s-worker
```

## Tailscale SAN Certificate

```bash
# Retrieve the Tailscale IP
TAILSCALE_IP=$(tailscale ip -4)
# Regenerate the API server certificate with the Tailscale SAN
sudo kubeadm init phase certs apiserver --apiserver-cert-extra-sans=$TAILSCALE_IP --overwrite
# Restart the API server and wait for it to be ready
kubectl -n kube-system delete pod -l component=kube-apiserver
kubectl wait --for=condition=Ready pod -n kube-system -l component=kube-apiserver --timeout=60s
# Update configuration with the Tailscale IP
sudo sed -i "s/192.168.1.10/$TAILSCALE_IP/g" /etc/kubernetes/admin.conf
cp /etc/kubernetes/admin.conf $HOME/.kube/config
```
