#!/usr/bin/env bash
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "This script must be run with sudo/root." >&2
  exit 1
fi

echo "[1/6] Updating packages"
apt update && apt upgrade -y

echo "[2/6] Installing base packages"
apt install -y curl wget git vim net-tools apt-transport-https ca-certificates gpg

echo "[3/6] Disabling swap"
swapoff -a
sed -i '/ swap / s/^/#/' /etc/fstab

echo "[4/6] Enabling kernel modules"
cat <<'EOM' > /etc/modules-load.d/k8s.conf
overlay
br_netfilter
EOM
modprobe overlay
modprobe br_netfilter

echo "[5/6] Kubernetes sysctl settings"
cat <<'EOM' > /etc/sysctl.d/k8s.conf
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
EOM
sysctl --system >/dev/null

echo "[6/6] Installing containerd"
apt install -y containerd
mkdir -p /etc/containerd
containerd config default > /etc/containerd/config.toml
sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
systemctl restart containerd
systemctl enable containerd

echo "VM preparation complete."
