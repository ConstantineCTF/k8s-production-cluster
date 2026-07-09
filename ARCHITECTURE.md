# Cluster Architecture

## 1) Physical Topology

```text
                    Local network (Bridge - 192.168.1.0/24)
+------------------------------------------------------------------+
| Host Machine - VMware Workstation 17.6                            |
|  +------------------------------------------------------------+  |
|  | k8s-control (control plane)                                |  |
|  | - kube-apiserver, etcd, scheduler, controller-manager      |  |
|  | - Prometheus                                               |  |
|  | - 4 GB RAM, 2 vCPU, 9.8 GB root disk (20 GB allocated)     |  |
|  | - LAN: 192.168.1.61 | Tailscale: 100.88.40.106            |  |
|  +------------------------------------------------------------+  |
|  +------------------------------------------------------------+  |
|  | k8s-worker (worker)                                        |  |
|  | - kubelet, kube-proxy, containerd                          |  |
|  | - Grafana, Alertmanager                                    |  |
|  | - NGINX Ingress Controller, nginx-web, postgres            |  |
|  | - 4 GB RAM, 2 vCPU, 38.2 GB disk (40 GB + LVM)            |  |
|  | - LAN: 192.168.1.62 | Tailscale: 100.82.121.78            |  |
|  +------------------------------------------------------------+  |
+------------------------------------------------------------------+

                    Remote access via Tailscale
+------------------------------------------------------------------+
| Remote laptop (work)                    Guest laptop              |
| - kubectl, SSH, port-forward            - kubectl, SSH            |
| - Tailscale: 100.121.129.50             - Tailscale (pending)     |
+------------------------------------------------------------------+
```

## 2) Kubernetes Components

| Component | Version | Node | Notes |
|-----------|---------|------|-------|
| kube-apiserver | 1.28.15 | control | SAN includes Tailscale IP for remote access |
| etcd | 3.5.9 | control | Local storage (non-federated) |
| kube-scheduler | 1.28.15 | control | Default scheduler |
| kube-controller-manager | 1.28.15 | control | Standard controllers |
| kubelet | 1.28.15 | both | systemd cgroup driver |
| kube-proxy | 1.28.15 | both | iptables mode |
| containerd | 2.2.2 | both | CRI runtime, SystemdCgroup=true |
| Calico | 3.27.4 | both | VXLAN encapsulation, NAT outgoing |
| CoreDNS | 1.10.1 | control | 2 replicas on control node |

## 3) Network Flow

```
kubectl (remote laptop) --Tailscale:6443--> kube-apiserver   (TLS, cert with Tailscale SAN)
kubelet                    ------> kube-apiserver:6443 (TLS bootstrap)
kube-proxy                 ------> kube-apiserver:6443 (kubeconfig)
Overlay Calico (VXLAN)    <-----> Pod-to-Pod between nodes
Pod -----> nginx-web:80   <------ Ingress Controller (NodePort 30635/32369)
Pod -----> postgres:5432  <------ Headless StatefulSet service
Prometheus -----> node-exporter:9100 (daemonset on each node)
```

## 4) Resource Allocation

| Node | Role | vCPU | RAM (allocated) | Root disk | Storage |
|------|------|------|-----------------|-----------|---------|
| k8s-control | Control plane | 2 | 4 GB | 9.8 GB (20 GB allocated) | VM storage |
| k8s-worker | Worker | 2 | 4 GB | 38.2 GB (40 GB + LVM) | VM storage |

**Host machine:** 16 GB total RAM (8 GB for VMs, 8 GB for host)

## 5) Persistent Storage

| Type | Provisioner | Class | Usage |
|------|-------------|-------|-------|
| Local Path | rancher/local-path-provisioner | local-path (default) | Postgres 10Gi PVC |
| Prometheus | rancher/local-path-provisioner | local-path | 20Gi PVC for metric retention |
| Grafana | rancher/local-path-provisioner | local-path | 10Gi PVC for dashboards/data |

## 6) Monitoring Stack

| Component | Deployment | Access |
|-----------|-----------|--------|
| Prometheus | Helm chart kube-prometheus-stack | Internal ClusterIP :9090 |
| Alertmanager | Helm chart kube-prometheus-stack | Internal ClusterIP :9093 |
| Grafana | Helm chart grafana/grafana (standalone) | Ingress grafana.k8s.local via NodePort |
| kube-state-metrics | Sub-chart kube-prometheus-stack | Internal |
| node-exporter | DaemonSet (both nodes) | Internal |

**Grafana credentials:** stored in `grafana-admin-secret` in `monitoring` namespace

## 7) Security Architecture

| Layer | Mechanism | Details |
|-------|-----------|---------|
| Network isolation | NetworkPolicy | `default-deny-ingress` on production; `allow-ingress-to-nginx` opens port 80 to ingress controller only |
| Remote access | Tailscale WireGuard VPN | No ports exposed on router; all access via Tailscale IPs |
| TLS API server | Self-signed CA + Tailscale SAN | Certificate regenerated post-init to include Tailscale IP |
| RBAC | Roles + RoleBindings | ServiceAccount `app-reader` with read access to pods/services/configmaps in production |
| Secret storage | etcd (base64) | Postgres password generated at deployment; etcd at-rest encryption not yet enabled |

## 8) Design Decisions

| Decision | Choice | Justification |
|----------|-------|--------------|
| Number of VMs | 2 (1 control + 1 worker) | Saves RAM/disk for learning; single worker suffices |
| Network | Bridge | Real LAN IPs enabling multi-machine collaboration and Tailscale |
| Calico encapsulation | VXLAN (vs IPIP) | IPIP caused routing issues on single-host multi-VM setup |
| Tailscale placement | On each VM | Direct SSH/kubectl without subnet routing |
| Grafana deployment | Standalone (separate) | Separate Helm chart with ingress, admin secret, explicit datasource |
| Control plane taint | Removed (NoSchedule) | Worker didn't have enough memory for all monitoring pods |
| Ingress controller type | NodePort (from LoadBalancer) | Bare-metal cluster without cloud load balancer |
