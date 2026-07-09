# 03 - Monitoring (Prometheus, Grafana, Alertmanager, Loki, Jaeger)

## Stack Components

| Component | Deployment Method | Namespace | Notes |
|-----------|------------------|-----------|-------|
| Prometheus | Helm (kube-prometheus-stack) | monitoring | Retention 15d, PVC 20Gi, ~30 alert rules active |
| Alertmanager | Helm (included) | monitoring | Slack + Email notifications, multi-channel routing |
| kube-state-metrics | Helm (included) | monitoring | K8s object metrics |
| node-exporter | DaemonSet (included) | both nodes | 1 per node |
| Grafana | Helm (grafana/grafana) | monitoring | Standalone, 5 dashboards, Prometheus+Loki+Jaeger datasource |
| Loki | Helm (grafana/loki) | logging | Log aggregation, PVC 10Gi, configurable retention |
| Promtail | DaemonSet (Helm) | logging | Log collection from all pods |
| Jaeger | Helm (jaegertracing/jaeger) | tracing | Distributed tracing, 10k traces in memory |

## Architecture

```
                     Grafana (Dashboards)
                     /        |        \
               Prometheus   Loki      Jaeger
              (Metrics)    (Logs)    (Traces)
                    \        |        /
                 Kubernetes Cluster
```

## Installation

### 1. Prometheus + Alertmanager Stack
```bash
# Add Prometheus repository
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
# Install kube-prometheus-stack (Prometheus + Alertmanager + kube-state-metrics + node-exporter)
helm upgrade --install kps prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --values ./.helm-values/prometheus-values.yaml
```

### 2. Alert Rules (~30 active rules)
```bash
# Apply custom alert rules
kubectl apply -f ./monitoring/prometheus-rules.yaml
```

### 3. Grafana
```bash
# Create the secret with the Grafana admin password (randomly generated)
kubectl create secret generic grafana-admin-secret \
  -n monitoring \
  --from-literal=admin-user=admin \
  --from-literal=admin-password=$(openssl rand -base64 18)

# Install Grafana via Helm
helm repo add grafana https://grafana.github.io/helm-charts
helm repo update
helm upgrade --install grafana grafana/grafana \
  --namespace monitoring \
  --values ./.helm-values/grafana-values.yaml
```

### 4. AlertManager Configuration (Slack + Email)
```bash
# Apply AlertManager configuration (Slack + Email)
kubectl apply -f ./.helm-values/alertmanager-config.yaml
```

### 5. Loki (Log Aggregation)
```bash
# Install Loki (log aggregation)
helm upgrade --install loki grafana/loki \
  --namespace logging --create-namespace \
  --values ./.helm-values/loki-values.yaml
```

### 6. Jaeger (Distributed Tracing)
```bash
# Add Jaeger repository
helm repo add jaegertracing https://jaegertracing.github.io/helm-charts
# Install Jaeger (distributed tracing)
helm upgrade --install jaeger jaegertracing/jaeger \
  --namespace tracing --create-namespace \
  --values ./.helm-values/jaeger-values.yaml
```

## Access

### Grafana
```bash
# Retrieve Grafana admin password
kubectl get secret grafana-admin-secret -n monitoring \
  -o jsonpath='{.data.admin-password}' | base64 -d

# Expose Grafana locally (port 3000)
kubectl port-forward -n monitoring svc/grafana 3000:80
# http://localhost:3000

# Test access via Ingress
curl -k https://192.168.1.61:30635/ -H "Host: grafana.k8s.local"
```

### Jaeger
```bash
# Expose Jaeger locally (port 16686)
kubectl port-forward -n tracing svc/jaeger-query 16686:16686
# http://localhost:16686
```

### Loki
```bash
# Expose Loki locally (port 3100)
kubectl port-forward -n logging svc/loki-gateway 3100:3100
# http://localhost:3100/ready
```

### Alertmanager
```bash
# Expose Alertmanager locally (port 9093)
kubectl port-forward -n monitoring svc/kps-kube-prometheus-stack-alertmanager 9093:9093
# http://localhost:9093
```

## Alert Rules (~30 active rules, 4 postgres + 2 nginx commented out)

### Kubernetes (8)
- `NodeNotReady` - Node not accessible (critical)
- `PodCrashLoopBackOff` - Pod in crash loop (critical)
- `KubeletDown` - Kubelet inaccessible (critical)
- `KubePodNotReady` - Pod not ready >10min (warning)
- `KubeDeploymentReplicasMismatch` - Insufficient replicas (warning)
- `KubeJobFailed` - Job failed (warning)
- `KubeVersionMismatch` - Inconsistent versions (warning)
- `KubeAPIRequestErrors` - API errors >5% (critical)

### Database - PostgreSQL (4 -- COMMENTED OUT, no exporter)
- `PostgresDown` - PostgreSQL stopped (critical)
- `PostgresHighConnectionCount` - >50 connections (warning)
- `PostgresLongRunningQueries` - Transactions >300s (warning)
- `PostgresDiskUsage` - DB space >8GB (warning)

### Capacity (6)
- `HighClusterCPUUsage` - Cluster CPU >80% (warning)
- `HighClusterMemoryUsage` - Cluster memory >85% (warning)
- `NodeCPUUsage` - Node CPU >90% (warning)
- `NodeMemoryUsage` - Node memory >90% (warning)
- `NodeDiskUsage` - Node disk >85% (warning)
- `PodResourceLimit` - Limits configured (info)

### Network (4)
- `IngressHighErrorRate` - Ingress errors >5% (critical)
- `IngressHighLatency` - p99 latency >3s (warning)
- `NetworkPacketDrop` - Packet loss (warning)
- `DNSResolutionFailed` - DNS failures >5% (warning)

### Storage (4)
- `PersistentVolumeFull` - PVC >85% (warning)
- `PersistentVolumeFullCritical` - PVC >95% (critical)
- `PVCPending` - PVC pending (warning)
- `StorageClassNotDefault` - StorageClass not default (info)

### Security (4)
- `NetworkPolicyDefaultDeny` - Zero-trust check (info)
- `SecretAccessAudit` - Frequent secret access (warning)
- `RoleBindingChange` - RoleBinding changes (warning)
- `CertificateExpiringSoon` - Certificate expires <7d (warning)

### Application (2 -- NginxDown + HPAMaxReplicas only active, no nginx exporter)
- `NginxDown` - nginx inaccessible (critical)
- `HPAMaxReplicas` - HPA at maximum (warning)

## Grafana Dashboards (5 custom dashboards)

### 1. Cluster Overview
Built-in dashboard (kube-prometheus-stack) with 19 panels.
- Node status, pods, resources
- CPU/memory/disk usage

### 2. Application Health (application-dashboard.json)
- nginx status, pod replicas, HPA
- HTTP requests, response time (p50/p95/p99)
- Error rate 4xx/5xx
- HPA replicas over time

### 3. PostgreSQL (postgres-dashboard.json)
- UP/DOWN status, active connections
- Database size
- Transactions per second
- Transaction duration
- DB disk space and PVC usage

### 4. Network Overview (network-dashboard.json)
- Ingress controller status
- Requests/s, 5xx errors, p99 latency
- Traffic by HTTP status (2xx/3xx/4xx/5xx)
- CoreDNS resolution
- DNS errors (NXDOMAIN, SERVFAIL)

### 5. Alerts Overview (alerts-dashboard.json)
- Active alerts by severity
- Alert history (24h)
- Top alerts by frequency
- Distribution by category

### Import dashboards
```bash
# Option 1: Via Grafana UI
kubectl port-forward -n monitoring svc/grafana 3000:80
# http://localhost:3000 -> Create -> Import -> paste JSON

# Option 2: Via Grafana API
GRAFANA_URL="http://admin:$(kubectl get secret grafana-admin-secret -n monitoring -o jsonpath='{.data.admin-password}' | base64 -d)@localhost:3000"
for dashboard in monitoring/grafana-dashboards/*.json; do
  curl -s -X POST "$GRAFANA_URL/api/dashboards/db" \
    -H "Content-Type: application/json" \
    -d "{\"dashboard\": $(cat $dashboard), \"overwrite\": true}"
done
```

## Troubleshooting

### Grafana init container fails (chown: Permission denied)
**Symptom:** Pod in CrashLoopBackOff, init container `init-chown-data` fails.
**Cause:** The `chown -R 472:472 /var/lib/grafana` fails on the hostPath of the local-path-provisioner.
**Solution:**
1. Disable the init container: `kubectl patch deployment -n monitoring grafana --type json -p '[{"op": "remove", "path": "/spec/template/spec/initContainers"}]'`
2. Fix PVC permissions: `make fix-grafana-pvc` (or debug pod with `chmod -R 777`)
3. Configure `securityContext.runAsUser: 472, fsGroup: 472` in grafana-values.yaml
4. Remove `grafana-piechart-panel` plugin from values (built-in since Grafana 8.x)

### Grafana does not start (plugin download timeout)
**Symptom:** Pod crashes with error "failed to install plugin grafana-piechart-panel: context deadline exceeded".
**Cause:** The worker does not have internet access to download plugins.
**Solution:** Remove the plugin from `grafana-values.yaml` (plugins: []) and the ConfigMap.

### Alert rules not applied
**Symptom:** Custom rules do not appear in Prometheus.
**Cause:** The YAML file was updated but `kubectl apply` was not re-run.
**Solution:** `kubectl apply -f monitoring/prometheus-rules.yaml`

### Pod-to-pod communication blocked (Calico)
**Symptom:** Pods in the same namespace cannot reach each other (connection timeout).
**Cause:** Possibly a Calico dataplane issue (VXLAN/eBPF). Felix log: "Failed to set vxlan tunnel device MTU".
**Solution (temporary):**
- Check MTU configuration: `kubectl get ippool default-ipv4-ippool -o yaml`
- Check Calico logs: `kubectl logs -n kube-system -l k8s-app=calico-node`
- Restart Calico: `kubectl rollout restart -n kube-system daemonset calico-node`
- If problem persists, disable eBPF: `kubectl patch felixconfiguration default --type merge -p '{"spec":{"bpfConnectTimeLoadBalancing":{"enabled":false}}}'`

### Intermittent API server connection
**Symptom:** "TLS handshake timeout" during kubectl commands.
**Cause:** Network instability between client and cluster.
**Solution:** Retry the command after a few seconds. Check connectivity with `kubectl cluster-info`.

## Runbooks (5 critical scenarios)

| Runbook | Description | File |
|---------|-------------|------|
| Node not ready | Recovery procedure for a NotReady node | `scripts/runbooks/runbook-node-not-ready.md` |
| Pod CrashLoop | Diagnosis and resolution of a pod in loop | `scripts/runbooks/runbook-pod-crashloop.md` |
| PostgreSQL down | Database restoration | `scripts/runbooks/runbook-postgres-down.md` |
| PVC full | Extension or cleanup of a persistent volume | `scripts/runbooks/runbook-pvc-full.md` |
| Secret access | Investigation of abnormal secret access | `scripts/runbooks/runbook-secret-access-audit.md` |

## AlertManager Notification Channels

| Channel | Type | Destination | Severity |
|---------|------|-------------|----------|
| `#k8s-alerts` | Slack | All alerts | All |
| `#k8s-critical` | Slack | Critical alerts | Critical |
| `#k8s-security` | Slack | Security events | Warning+ |
| `#k8s-capacity` | Slack | Capacity alerts | Warning+ |
| `#k8s-database` | Slack | Database alerts | All |
| Email | Email | admin@example.com | Critical |

## Complete Documentation

See [ARCHITECTURE-MONITORING.md](./ARCHITECTURE-MONITORING.md) for the complete architecture, metrics, thresholds, and advanced procedures.

---

**[02 - Kubernetes Installation](02-kubernetes-setup.md)** | **Next: [04 - Workloads ->](04-workloads.md)**
