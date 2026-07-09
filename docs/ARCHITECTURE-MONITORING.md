# Kubernetes Monitoring Architecture

> **Complete monitoring stack documentation - Alerting, Dashboards, Tracing, Logging and Runbooks**

**Last updated:** June 1, 2026
**Version:** 2.0

---

## Table of Contents

1. [Overview](#1-overview)
2. [Stack Components](#2-stack-components)
3. [Alert Architecture](#3-alert-architecture)
4. [Grafana Dashboards](#4-grafana-dashboards)
5. [Alerting Rules](#5-alerting-rules)
6. [Distributed Tracing (Jaeger)](#6-distributed-tracing-jaeger)
7. [Log Aggregation (Loki)](#7-log-aggregation-loki)
8. [Runbooks](#8-runbooks)
9. [Installation and Configuration](#9-installation-and-configuration)
10. [Appendices](#10-appendices)

---

## 1. Overview

### Objective
The monitoring stack provides complete visibility into the Kubernetes cluster status, deployed applications, and infrastructure security.

### Components
```
                          +-----------------------+
                          |       Grafana         |
                          |  (Dashboards + UI)    |
                          +----------+------------+
                   +----------------+----------------+
                   |                |                |
                   v                v                v
            +----------+    +----------+    +----------+
            |Prometheus|    |   Loki   |    |  Jaeger  |
            |(Metrics) |    |  (Logs)  |    |(Traces)  |
            +----+-----+    +----+-----+    +----+-----+
                 |              |               |
                 v              v               v
          +-------------------------------------------+
          |           Kubernetes Cluster              |
          |  (kube-api, kubelet, pods, nodes, etc.)   |
          +-------------------------------------------+
```

---

## 2. Stack Components

| Component | Version | Namespace | Role | PVC | Retention |
|-----------|---------|-----------|------|-----|-----------|
| **Prometheus** | kube-prometheus-stack | monitoring | Metrics collection | 20Gi | 15 days |
| **Alertmanager** | kube-prometheus-stack | monitoring | Alert management | - | - |
| **Grafana** | Helm grafana/grafana | monitoring | Visualization and dashboards | 10Gi | - |
| **kube-state-metrics** | kube-prometheus-stack | monitoring | K8s object metrics | - | - |
| **node-exporter** | kube-prometheus-stack | monitoring | Node metrics | - | - |
| **Loki** | Helm grafana/loki | logging | Log aggregation | 10Gi | Configurable |
| **Promtail** | Helm grafana/loki | logging | Log collection | - | - |
| **Jaeger** | Helm jaegertracing/jaeger | tracing | Distributed tracing | - | Memory (10k traces) |
| **Jaeger Agent** | Helm jaegertracing/jaeger | tracing | Trace sidecar | - | - |

### Network Architecture
```
grafana.k8s.local ---> Ingress NGINX ---> Grafana (ClusterIP:80)
                                          +--- Prometheus (9090)
                                          +--- Loki (3100)
                                          +--- Jaeger (16686)

Prometheus ---> Scrape: kubelet, nodes, pods, api-server, ingress
Alertmanager --> Routes: slack, email
Loki ----------> Collect: pod logs via Promtail DaemonSet
Jaeger --------> Receive: traces via Agent DaemonSet
```

---

## 3. Alert Architecture

### 3.1 Notification Channel
AlertManager is configured to send alerts via:
- **Slack** - Real-time notifications in dedicated channels
- **Email** - Critical alerts sent to admin@example.com

### 3.2 Slack Channels
| Channel | Role | Severity | Frequency |
|---------|------|----------|-----------|
| `#k8s-alerts` | All alerts | All | 4h |
| `#k8s-critical` | Critical alerts only | Critical | 1h |
| `#k8s-security` | Security events | Warning+ | 30min |
| `#k8s-capacity` | Capacity alerts | Warning+ | 2h |
| `#k8s-database` | Database alerts | All | 5min |

### 3.3 Alert Routing
```yaml
Alert received --> Group by (namespace, severity, alertname)
                     |
                     v
              +----------------+
              | Default Route |----> #k8s-alerts
              +-------+--------+
                     |
        +------------+------------+
        v            v            v
   Critical       Warning       Security
   ---------      --------      --------
   Email+Slack    #k8s-warnings #k8s-security
   #k8s-critical  4h interval   30min interval
   1h interval
```

### 3.4 Inhibition Rules
- WARNING alerts are suppressed if a corresponding CRITICAL alert is active
- Capacity alerts suppress warning/info alerts in the same namespace

---

## 4. Grafana Dashboards

### 4.1 Dashboard List

| Dashboard | UID | Description | Panels |
|-----------|-----|-------------|--------|
| **Cluster Overview** | (built-in) | K8s cluster overview | 19 |
| **Application Health** | `application-health` | nginx app health, HPA, errors | 8 |
| **PostgreSQL** | `postgres-performance` | DB performance, connections, storage | 7 |
| **Network Overview** | `network-overview` | Ingress traffic, DNS, packets | 8 |
| **Alerts Overview** | `alerts-overview` | Active alerts, trends, categories | 6 |

### 4.2 Panel Details

#### Application Health
```
+---------+---------+---------+---------+
| Status  | Pods    | HPA     | CPU HPA |
| nginx   | nginx   |Replicas |  Usage  |
+---------+---------+---------+---------+
|         nginx HTTP requests (RPS)       |
+-----------------------------------------+
|    Response time (p50/p95/p99)          |
+-----------------------------------------+
|  HTTP error rate (4xx/5xx)              |
+-----------------------------------------+
|  HPA replicas over time                 |
+-----------------------------------------+
```

#### PostgreSQL Dashboard
```
+---------+---------+---------+
| PG      | Connec- | DB Size |
| UP/DOWN | tions   |         |
+---------+---------+---------+
|    Transactions per second   |
+------------------------------+
|    Transaction duration      |
+--------------+---------------+
| DB space     |  PVC Usage    |
+--------------+---------------+
```

### 4.3 Import Dashboards
```bash
# Dashboards are in monitoring/grafana-dashboards/
# To import via Grafana API:
kubectl port-forward -n monitoring svc/grafana 3000:80
# http://localhost:3000 -> Create -> Import -> Paste JSON
```

---

## 5. Alerting Rules

### 5.1 Categories

| Category | Rules | Severity | Description |
|----------|-------|----------|-------------|
| **kubernetes** | 8 | critical/warning | K8s infrastructure (nodes, pods, kubelet, API) |
| **database** | 4 | critical/warning | PostgreSQL (availability, connections, queries, space) |
| **capacity** | 6 | warning | Resources (CPU, memory, disk, pod limits) |
| **network** | 4 | critical/warning | Ingress, DNS, network packets |
| **storage** | 4 | critical/warning | PVC, disk space, StorageClass |
| **security** | 4 | warning | Secret access, RoleBindings, certificates |
| **application** | 4 | critical/warning | nginx, HPA, application errors |

### 5.2 Complete List of 34 Rules

#### Kubernetes (8)
1. `NodeNotReady` - Node not accessible (critical)
2. `PodCrashLoopBackOff` - Pod in crash loop (critical)
3. `KubeletDown` - Kubelet inaccessible (critical)
4. `KubePodNotReady` - Pod not ready >10min (warning)
5. `KubeDeploymentReplicasMismatch` - Insufficient replicas (warning)
6. `KubeJobFailed` - Job failed (warning)
7. `KubeVersionMismatch` - Inconsistent K8s versions (warning)
8. `KubeAPIRequestErrors` - API errors >5% (critical)

#### Database (4)
1. `PostgresDown` - PostgreSQL stopped (critical)
2. `PostgresHighConnectionCount` - >50 connections (warning)
3. `PostgresLongRunningQueries` - Transactions >300s (warning)
4. `PostgresDiskUsage` - DB space >8GB (warning)

#### Capacity (6)
1. `HighClusterCPUUsage` - Cluster CPU >80% (warning)
2. `HighClusterMemoryUsage` - Cluster memory >85% (warning)
3. `NodeCPUUsage` - Node CPU >90% (warning)
4. `NodeMemoryUsage` - Node memory >90% (warning)
5. `NodeDiskUsage` - Node disk >85% (warning)
6. `PodResourceLimit` - Limits configured (info)

#### Network (4)
1. `IngressHighErrorRate` - Ingress errors >5% (critical)
2. `IngressHighLatency` - p99 latency >3s (warning)
3. `NetworkPacketDrop` - Packet loss (warning)
4. `DNSResolutionFailed` - DNS failures >5% (warning)

#### Storage (4)
1. `PersistentVolumeFull` - PVC >85% (warning)
2. `PersistentVolumeFullCritical` - PVC >95% (critical)
3. `PVCPending` - PVC pending (warning)
4. `StorageClassNotDefault` - StorageClass not default (info)

#### Security (4)
1. `NetworkPolicyDefaultDeny` - Zero-trust check (info)
2. `SecretAccessAudit` - Frequent secret access (warning)
3. `RoleBindingChange` - RoleBinding changes (warning)
4. `CertificateExpiringSoon` - Certificate expires <7d (warning)

#### Application (4)
1. `NginxDown` - nginx inaccessible (critical)
2. `NginxHighResponseTime` - Response time >2s (warning)
3. `HPAMaxReplicas` - HPA at maximum (warning)
4. `ApplicationErrorRate` - 5xx errors >5% (warning)

### 5.3 Thresholds and Periods
| Metric | Warning Threshold | Critical Threshold | Period |
|--------|-------------------|--------------------|--------|
| Cluster CPU | >80% | - | 5min |
| Cluster Memory | >85% | - | 5min |
| Node CPU | >90% | - | 10min |
| Node Disk | >85% | - | 5min |
| PVC Usage | >85% | >95% | 5min/2min |
| API Errors | - | >5% | 5min |
| Ingress Errors | - | >5% | 5min |
| PG Connections | >50 | - | 5min |
| PG Transactions | >300s | - | 5min |
| Nodes NotReady | - | 1+ | 5min |
| Certificates expire | <7d | - | 1h |

---

## 6. Distributed Tracing (Jaeger)

### 6.1 Configuration
Jaeger is deployed in the `tracing` namespace with the following components:
- **Jaeger Collector:** Receives traces from applications
- **Jaeger Query:** Web interface to visualize traces
- **Jaeger Agent:** DaemonSet on each node to collect local traces

### 6.2 Installation
```bash
helm repo add jaegertracing https://jaegertracing.github.io/helm-charts
helm upgrade --install jaeger jaegertracing/jaeger \
  --namespace tracing --create-namespace \
  --values .helm-values/jaeger-values.yaml
```

### 6.3 Web Access
```
URL: https://jaeger.k8s.local:30635
kubectl port-forward -n tracing svc/jaeger-query 16686:16686
http://localhost:16686
```

### 6.4 Application Integration
```bash
# To instrument an nginx application:
# Add the tracing header
export JAEGER_AGENT_HOST="localhost"
export JAEGER_AGENT_PORT=6831

# Example with the opentracing-nginx module
# docker run -e JAEGER_AGENT_HOST=jaeger-agent.tracing.svc.cluster.local nginx:1.27-alpine
```

---

## 7. Log Aggregation (Loki)

### 7.1 Configuration
Loki is deployed in the `logging` namespace with:
- **Loki (Single Binary):** Log storage and query engine
- **Promtail:** DaemonSet collecting logs from all pods
- **Gateway:** Single entry point for Grafana

### 7.2 Installation
```bash
helm repo add grafana https://grafana.github.io/helm-charts
helm upgrade --install loki grafana/loki \
  --namespace logging --create-namespace \
  --values .helm-values/loki-values.yaml
```

### 7.3 Log Sources
| Source | Method | Type |
|--------|--------|------|
| Kubernetes Pods | Promtail (auto-discovery) | stdout/stderr |
| Annotated applications | Promtail (annotation `kubernetes.io/log-collect: true`) | stdout/stderr |
| System (logs) | Promtail (system files) | /var/log/* |

### 7.4 Querying Logs
```bash
# In Grafana:
# Data Source: Loki
# Example queries:
{namespace="production"} |= "error"
{namespace="production", pod=~"nginx.*"} |= "5xx"
{namespace="monitoring"} |= "alertmanager" |= "fire"

# Via CLI:
kubectl logs -n production -l app=nginx-web --tail=50
```

### 7.5 Automatic Labels
Promtail automatically adds these labels:
- `namespace` - Pod namespace
- `pod` - Pod name
- `container` - Container name
- `job` - Job name
- `instance` - Instance name

---

## 8. Runbooks

### 8.1 Available Runbooks

| Runbook | Associated Alerts | File |
|---------|-------------------|------|
| Node not ready | `NodeNotReady` | `scripts/runbooks/runbook-node-not-ready.md` |
| Pod in CrashLoop | `PodCrashLoopBackOff` | `scripts/runbooks/runbook-pod-crashloop.md` |
| PostgreSQL down | `PostgresDown` | `scripts/runbooks/runbook-postgres-down.md` |
| PVC full | `PersistentVolumeFull`, `PersistentVolumeFullCritical` | `scripts/runbooks/runbook-pvc-full.md` |
| Secret access | `SecretAccessAudit` | `scripts/runbooks/runbook-secret-access-audit.md` |

### 8.2 Runbook Structure
Each runbook contains:
1. **Description** - What happened
2. **Symptoms** - How to recognize the problem
3. **Procedure** - Resolution steps with commands
4. **Advanced solutions** - If previous steps fail
5. **Verification** - How to confirm resolution
6. **Post-mortem** - Root cause documentation

### 8.3 Response Levels
| Severity | Response Time | Resolution Time | Notification |
|----------|---------------|-----------------|--------------|
| **Critical** | < 5 minutes | < 15 minutes | Email + Slack #k8s-critical |
| **Warning** | < 15 minutes | < 1 hour | Slack #k8s-warnings |
| **Info** | < 1 hour | < 24 hours | Slack #k8s-alerts |

---

## 9. Installation and Configuration

### 9.1 Quick Installation (Makefile)

```bash
# Deploy the entire monitoring stack
make deploy-monitoring
```

### 9.2 Manual Installation

```bash
# 1. Deploy Prometheus + Alertmanager + kube-state-metrics
helm upgrade --install kps prometheus-community/kube-prometheus-stack \
  --namespace monitoring --values .helm-values/prometheus-values.yaml

# 2. Apply alerting rules
kubectl apply -f monitoring/prometheus-rules.yaml

# 3. Deploy Grafana
kubectl create secret generic grafana-admin-secret \
  -n monitoring \
  --from-literal=admin-user=admin \
  --from-literal=admin-password=$(openssl rand -base64 18)

helm upgrade --install grafana grafana/grafana \
  --namespace monitoring --values .helm-values/grafana-values.yaml

# 4. Configure AlertManager
kubectl apply -f .helm-values/alertmanager-config.yaml

# 5. Deploy Loki
helm upgrade --install loki grafana/loki \
  --namespace logging --create-namespace \
  --values .helm-values/loki-values.yaml

# 6. Deploy Jaeger
helm upgrade --install jaeger jaegertracing/jaeger \
  --namespace tracing --create-namespace \
  --values .helm-values/jaeger-values.yaml
```

### 9.3 Import Grafana Dashboards

```bash
# Option 1: Via web UI (recommended first time)
kubectl port-forward -n monitoring svc/grafana 3000:80
# http://localhost:3000 -> Create -> Import -> Paste JSON

# Option 2: Via Grafana API (automation)
GRAFANA_URL="http://admin:$(kubectl get secret grafana-admin-secret -n monitoring -o jsonpath='{.data.admin-password}' | base64 -d)@localhost:3000"

# Import each dashboard
for dashboard in monitoring/grafana-dashboards/*.json; do
  curl -s -X POST "$GRAFANA_URL/api/dashboards/db" \
    -H "Content-Type: application/json" \
    -d "{\"dashboard\": $(cat $dashboard), \"overwrite\": true}"
done
```

### 9.4 Verification

```bash
# Verify everything is deployed
kubectl get pods -n monitoring
kubectl get pods -n logging
kubectl get pods -n tracing

# Check alerting rules
kubectl get prometheusrule -A
kubectl describe prometheusrule production-alert-rules -n monitoring

# Check Prometheus targets
kubectl port-forward -n monitoring svc/kps-kube-prometheus-stack-prometheus 9090:9090
# http://localhost:9090/targets

# Check endpoints
kubectl get svc -n monitoring
kubectl get svc -n logging
kubectl get svc -n tracing
```

---

## 10. Appendix A - Key Metrics

### Kubernetes Metrics
| Metric | Source | Description |
|--------|--------|-------------|
| `kube_node_status_condition` | kube-state-metrics | Node status |
| `kube_pod_status_phase` | kube-state-metrics | Pod phase |
| `kube_deployment_status_replicas_available` | kube-state-metrics | Available replicas |
| `kube_pod_container_status_waiting_reason` | kube-state-metrics | Waiting reason |
| `kube_horizontalpodautoscaler_status_current_replicas` | kube-state-metrics | Current HPA replicas |
| `up` | Prometheus | Endpoint availability |
| `apiserver_request_total` | API server | API requests |

### Infrastructure Metrics
| Metric | Source | Description |
|--------|--------|-------------|
| `node_cpu_seconds_total` | node-exporter | Node CPU |
| `node_memory_MemAvailable_bytes` | node-exporter | Available memory |
| `node_filesystem_avail_bytes` | node-exporter | Available disk space |
| `node_network_receive_drop_total` | node-exporter | Dropped network packets |

### Ingress Metrics
| Metric | Source | Description |
|--------|--------|-------------|
| `nginx_ingress_controller_requests` | Ingress NGINX | Ingress requests |
| `nginx_ingress_controller_request_duration_seconds` | Ingress NGINX | Ingress latency |
| `coredns_dns_requests_total` | CoreDNS | DNS requests |
| `coredns_dns_responses_total` | CoreDNS | DNS responses |

### PostgreSQL Metrics
| Metric | Source | Description |
|--------|--------|-------------|
| `pg_up` | postgres-exporter | PostgreSQL up/down |
| `pg_stat_activity_count` | postgres-exporter | Active connections |
| `pg_stat_activity_max_tx_duration` | postgres-exporter | Max transaction duration |
| `pg_database_size_bytes` | postgres-exporter | Database size |
| `pg_stat_database_xact_commit` | postgres-exporter | Transaction commits |
| `pg_stat_database_xact_rollback` | postgres-exporter | Transaction rollbacks |

### Storage Metrics
| Metric | Source | Description |
|--------|--------|-------------|
| `kubelet_volume_stats_used_bytes` | kubelet | PVC usage |
| `kubelet_volume_stats_capacity_bytes` | kubelet | PVC capacity |
| `kube_persistentvolumeclaim_status_phase` | kube-state-metrics | PVC status |
| `kube_storageclass_info` | kube-state-metrics | StorageClass info |

### Security Metrics
| Metric | Source | Description |
|--------|--------|-------------|
| `certmanager_certificate_expiration_seconds` | cert-manager | Certificate expiration |
| `kube_rolebinding_created` | kube-state-metrics | RoleBinding creation |

---

## Appendix B - Complete Architecture Diagram

```
                    +-----------------------------------------+
                    |        USER INTERFACE                    |
                    |                                          |
                    |  +------------+  +---------------+       |
                    |  |   Grafana  |  | Jaeger Query  |       |
                    |  |  :3000/80  |  |   :16686      |       |
                    |  +-----+------+  +-------+-------+       |
                    +--------+------------------+--------------+
                             |                  |
              +--------------+------------------+--------------+
              |              v                  v              |
              |  +------------------------+  +-------------+  |
              |  |      Loki              |  |   Jaeger    |  |
              |  | (Log Aggregation)      |  |  (Tracing)  |  |
              |  +-----------+------------+  +------+------+  |
              |             |                       |         |
              |             v                       v         |
              |  +----------------------------------------+  |
              |  |           Prometheus                    |  |
              |  |      (Metrics + Alerting)               |  |
              |  +------------------+---------------------+  |
              |                     |                        |
              +---------------------+------------------------+
                                    |
         +--------------------------+--------------------------+
         v                          v                          v
   +----------+             +----------------+          +----------+
   | kubelet  |             |  Alertmanager  |          |node-exp. |
   | Metrics  |             | (Slack/Email)  |          | Metrics  |
   +----------+             +----------------+          +----------+
         v
   +--------------------------------------------------------------+
   |                    Kubernetes Cluster                        |
   |  +---------+  +---------+  +----------+  +----------------+  |
   |  | nginx   |  |postgres |  |Prometheus|  |   API          |  |
   |  | :80/8080|  | :5432   |  | :9090    |  | :6443          |  |
   |  +---------+  +---------+  +----------+  +----------------+  |
   +--------------------------------------------------------------+
```

---

## Appendix C - Quick Useful Commands

```bash
# === PROMETHEUS ===
# View targets
kubectl port-forward -n monitoring svc/kps-kube-prometheus-stack-prometheus 9090:9090

# View alerts
kubectl port-forward -n monitoring svc/kps-kube-prometheus-stack-alertmanager 9093:9093

# View rules
kubectl get prometheusrule -A

# === GRAFANA ===
# Password
kubectl get secret grafana-admin-secret -n monitoring -o jsonpath='{.data.admin-password}' | base64 -d

# Port-forward
kubectl port-forward -n monitoring svc/grafana 3000:80

# === LOKI ===
# Port-forward
kubectl port-forward -n logging svc/loki-gateway 3100:3100

# === JAEGER ===
# Port-forward
kubectl port-forward -n tracing svc/jaeger-query 16686:16686

# === ALERTMANAGER ===
# View configuration
kubectl get secret -n monitoring alertmanager-kps-kube-prometheus-stack-alertmanager -o jsonpath='{.data.alertmanager\.yaml}' | base64 -d

# === RUNBOOKS ===
# Read a runbook
cat scripts/runbooks/runbook-node-not-ready.md
```

---

**Document generated:** June 1, 2026
**Version:** 2.0
**Repository:** https://github.com/example-org/kubernetes-infrastructure
