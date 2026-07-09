![Static Badge](https://img.shields.io/badge/Kubernetes-v1.28.15-326CE5?logo=kubernetes&logoColor=white)
![Static Badge](https://img.shields.io/badge/Ubuntu-26.04_LTS-E95420?logo=ubuntu&logoColor=white)
![Static Badge](https://img.shields.io/badge/Calico-v3.27.4-525FFB?logo=calico&logoColor=white)
![Static Badge](https://img.shields.io/badge/Helm-v3.21.0-0F1689?logo=helm&logoColor=white)
![Static Badge](https://img.shields.io/badge/Prometheus-kube--prometheus--stack-E6522C?logo=prometheus&logoColor=white)
![Static Badge](https://img.shields.io/badge/Grafana-standalone-F46800?logo=grafana&logoColor=white)
![Static Badge](https://img.shields.io/badge/Tailscale-WireGuard_VPN-24292F?logo=tailscale&logoColor=white)
![Static Badge](https://img.shields.io/badge/License-MIT-green)
![Static Badge](https://img.shields.io/badge/Status-Complete-brightgreen)

---

# Production-Grade Kubernetes Infrastructure

> **2-node Kubernetes cluster hosted on VMware, accessible remotely via Tailscale.**
> Complete documentation with monitoring, ingress, network policies, and automation.

---

## Table of Contents

- [Project Overview](#project-overview)
- [Architecture](#architecture)
- [Technologies Used](#technologies-used)
- [Workloads](#workloads)
- [Monitoring](#monitoring)
- [Security](#security)
- [Quick Start Guide](#quick-start-guide)
- [Documentation](#documentation)
- [Project Structure](#project-structure)
- [Technical Decisions](#technical-decisions)
- [License](#license)

---

## Project Overview

This project sets up a **complete and operational Kubernetes cluster** composed of **2 nodes** (1 control plane + 1 worker), hosted on 2 VMware Workstation 17.6 virtual machines running on a **home desktop**. Remote access is via **Tailscale** (WireGuard VPN) from a **remote work laptop**, with the possibility of adding a collaborator.

The infrastructure includes **real workloads** (nginx with auto-scaling, PostgreSQL with persistent storage), **complete monitoring** (Prometheus, Alertmanager, Grafana, kube-state-metrics, node-exporter), an **NGINX ingress controller** with TLS termination, and **zero-trust network policies**.

| VM | Role | vCPU | RAM | Root Disk | LAN IP | Tailscale IP |
|----|------|------|-----|-----------|--------|--------------|
| k8s-control | Control plane | 2 | 4 GB | 9.8 GB | 192.168.1.61 | 100.88.40.106 |
| k8s-worker | Worker | 2 | 4 GB | 38.2 GB | 192.168.1.62 | 100.82.121.78 |

---

## Architecture

```
                    Local network (Bridge - 192.168.1.0/24)
+------------------------------------------------------------------+
|            Host Machine - VMware Workstation 17.6                 |
|  +------------------------------------------------------------+  |
|  | k8s-control                                                |  |
|  | - kube-apiserver, etcd, scheduler, controller-manager      |  |
|  | - Prometheus                                               |  |
|  | - LAN: 192.168.1.61 | Tailscale: 100.88.40.106             |  |
|  +------------------------------------------------------------+  |
|  +------------------------------------------------------------+  |
|  | k8s-worker                                                 |  |
|  | - kubelet, kube-proxy, containerd                          |  |
|  | - Grafana, Alertmanager                                    |  |
|  | - nginx-web (2 pods, HPA), postgres (1 pod, 10Gi PVC)      |  |
|  | - NGINX Ingress Controller                                 |  |
|  | - LAN: 192.168.1.62 | Tailscale: 100.82.121.78             |  |
|  +------------------------------------------------------------+  |
+------------------------------------------------------------------+

                    Remote access via Tailscale VPN
+------------------------------------------------------------------+
| Remote laptop (work)               Guest laptop (invited)         |
| - kubectl, SSH, port-forward       - kubectl, SSH                 |
| - Tailscale: 100.121.129.50        - Tailscale (pending)          |
+------------------------------------------------------------------+
```

---

## Technologies Used

| Technology | Version | Role |
|------------|---------|------|
| **Kubernetes** | v1.28.15 | Container orchestrator |
| **Containerd** | 2.2.2 | Container runtime (SystemdCgroup) |
| **Calico** | v3.27.4 | CNI plugin (VXLAN encapsulation) |
| **CoreDNS** | 1.10.1 | Cluster DNS |
| **Helm** | v3.21.0 | Kubernetes package manager |
| **Prometheus** | kube-prometheus-stack | Metrics collection (15d retention, 20Gi PVC) |
| **Grafana** | Standalone (Helm chart) | Visualization and dashboards (admin secret, ingress) |
| **Alertmanager** | Bundle Prometheus | Alert management (1/1 replica) |
| **NGINX Ingress** | Official Helm chart | Ingress controller (NodePort) |
| **Tailscale** | Latest | WireGuard VPN for remote access |
| **Ubuntu** | 26.04 LTS (resolute) | VM operating system |

---

## Workloads Deployed

| Workload | Type | Replicas | Storage | Exposure |
|----------|------|----------|---------|----------|
| nginx-web | Deployment | 2 (HPA 2-6, 70% CPU) | - | NodePort 30080 + Ingress |
| postgres | StatefulSet | 1 | 10 Gi (local-path) | Headless service |
| production-ingress | Ingress | - | - | host k8s.local, self-signed TLS |

### Auto-scaling

The nginx deployment is configured with an **HorizontalPodAutoscaler (HPA)**:
- **CPU target**: 70% utilization
- **Memory target**: 80% utilization
- **Min pods**: 2
- **Max pods**: 6
- **Metrics**: collected by metrics-server

---

## Monitoring

The complete monitoring stack is installed in the `monitoring` namespace:

```bash
# Retrieve Grafana admin password
kubectl get secret grafana-admin-secret -n monitoring \
  -o jsonpath='{.data.admin-password}' | base64 -d

# Note: If the password was reset via grafana-cli, the secret value
# may be outdated. The current password is "admin" (manually reset).

# Port-forward to access Grafana UI
kubectl port-forward -n monitoring svc/grafana 3000:80
# http://localhost:3000
```

**Configured alerts** (file `monitoring/prometheus-rules.yaml`):
- `NodeNotReady` - Kubernetes node not ready (critical, 5 min)
- `PodCrashLoopBackOff` - Pod in crash loop (warning, 5 min)
- `HighClusterCPUUsage` - CPU usage > 80% (warning, 5 min)
- `HighClusterMemoryUsage` - Memory usage > 85% (warning, 5 min)

---

## Security

| Layer | Mechanism |
|-------|-----------|
| Network isolation | NetworkPolicy `default-deny-ingress` + `allow-ingress-to-nginx` |
| Remote access | Tailscale VPN (no ports exposed on router) |
| TLS API server | Self-signed certificate with Tailscale SAN |
| RBAC | ServiceAccount `app-reader` with limited access |
| Secrets | Postgres password generated at deployment (`openssl rand`) |

---

## Remote Access (for collaborators)

```bash
# Copy kubeconfig from control node
scp root@100.88.40.106:~/kubernetes-infrastructure/kubeconfig ~/.kube/config

# Verify access
kubectl get nodes -o wide

# Test Ingress
curl -k https://192.168.1.61:30635/ -H "Host: k8s.local"
```

---

## Quick Start Guide

```bash
# 1. Clone the repository
git clone https://github.com/example-org/kubernetes-infrastructure.git

# 2. Follow the steps in order
docs/01-preparation-vms.md     # VM creation
docs/02-kubernetes-setup.md    # Kubernetes installation
docs/03-monitoring.md          # Monitoring setup
docs/04-workloads.md           # Application deployment
docs/05-testing.md             # Tests and validation
```

Quick access to existing cluster:
```bash
# Copy kubeconfig
scp root@100.88.40.106:~/kubernetes-infrastructure/kubeconfig ~/.kube/config

# Verify access
kubectl get nodes -o wide

# Test Ingress
curl -k https://192.168.1.61:30635/ -H "Host: k8s.local"
```

---

## Documentation

| Document | Description |
|----------|-------------|
| [ARCHITECTURE.md](ARCHITECTURE.md) | Detailed architecture, networking, storage, security |
| [SETUP.md](SETUP.md) | Complete step-by-step installation guide |
| [QUICKSTART.md](QUICKSTART.md) | Quick start for collaborators |
| [TROUBLESHOOTING.md](TROUBLESHOOTING.md) | Troubleshooting guide with known solutions |
| [SECURITY.md](SECURITY.md) | Security policies and recommendations |
| [docs/](docs/) | Step-by-step documentation (5 steps + log) |

### Documentation Path

The recommended path follows the numeric order of documents in `docs/`:

1. [01 - VM Creation](docs/01-preparation-vms.md)
2. [02 - Kubernetes Installation](docs/02-kubernetes-setup.md)
3. [03 - Monitoring](docs/03-monitoring.md)
4. [04 - Workloads](docs/04-workloads.md)
5. [05 - Tests and Validation](docs/05-testing.md)
6. [Complete Command Log](docs/06-setup-log.md)

---

## Project Structure

```
kubernetes-infrastructure/
  README.md                     This file
  LICENSE                       MIT License
  ARCHITECTURE.md               Architecture and design decisions
  SETUP.md                      Complete installation guide
  QUICKSTART.md                 Quick start guide
  TROUBLESHOOTING.md            Troubleshooting guide
  SECURITY.md                   Security guide
  docs/
    01-preparation-vms.md       VM creation
    02-kubernetes-setup.md      Detailed Kubernetes installation
    03-monitoring.md            Monitoring configuration
    04-workloads.md             Workload deployment
    05-testing.md               Tests and validation
    06-setup-log.md             Complete command log
  kubernetes/
    namespace.yaml              Namespaces + RBAC + NetworkPolicies
    configmap-app.yaml          Application ConfigMap
    postgres-statefulset.yaml   PostgreSQL StatefulSet
    ingress.yaml                NGINX Ingress for k8s.local
    networkpolicy-allow-ingress.yaml  Ingress access policy
    deployments/
      nginx-deployment.yaml     nginx deployment + Service + HPA
  monitoring/
    prometheus-rules.yaml       Custom alerting rules
    prometheus-config.yaml      Additional scraping configuration
    grafana-dashboards/
      cluster-dashboard.json    Cluster dashboard (19 panels)
      application-dashboard.json  Application dashboard
      postgres-dashboard.json     PostgreSQL dashboard
      network-dashboard.json      Network dashboard
      alerts-dashboard.json       Alerts dashboard
  Makefile                      Task automation
  .helm-values/
    grafana-values.yaml         Grafana Helm values
    prometheus-values.yaml      kube-prometheus-stack Helm values
  scripts/
    setup-vms.sh                VM preparation script (reference)
    setup-kubernetes.sh         K8s installation script (reference)
    init-cluster.sh             Cluster initialization script (reference)
    health-check.sh             Health check script
    backup-etcd.sh              etcd backup script
  terraform/
    README.md                   Terraform documentation (vSphere reference)
    main.tf                     Terraform configuration (unused)
    variables.tf
    outputs.tf
    vmware-resources.tf
    terraform.tfvars.example
```

---

## Key Technical Decisions

- **2 VMs only**: Single worker suffices for learning; saves RAM and disk
- **Bridge network**: VMs get real LAN IPs, enabling multi-machine collaboration
- **Calico VXLAN** (vs IPIP): IPIP caused routing issues on single-host multi-VM setups; VXLAN solves the problem
- **Tailscale on each VM**: Direct SSH and kubectl access from anywhere, without subnet routing
- **API server certificate with Tailscale SAN**: Proper TLS without `--insecure-skip-tls-verify`
- **Standalone Grafana**: Separate Helm chart with admin secret, ingress, and preconfigured datasource
- **Control plane taint removed**: Worker didn't have enough memory for all monitoring pods
- **NodePort ingress controller**: Bare-metal cluster without cloud load balancer

---

## License

This project is licensed under the **MIT** license. See [LICENSE](./LICENSE).

Project - 2026
