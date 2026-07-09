# 05 — Tests and Validation

## Cluster Health

```bash
# Check overall cluster health
kubectl get nodes -o wide
kubectl cluster-info
kubectl get pods -A
kubectl top nodes
kubectl top pods -A
```

## Workload Verification

```bash
# List all production resources
kubectl get all -n production
kubectl get pvc -n production
kubectl get ingress -n production
kubectl get hpa -n production
```

## Ingress Test

```bash
# The Ingress controller is on the worker (192.168.1.62), NodePort varies
# Verify the port: kubectl get svc -n ingress-nginx ingress-nginx-controller
curl -k https://192.168.1.62:30635/ -H "Host: k8s.local"
# Expected response: nginx welcome page
```

## Network Policy Test

```bash
# Verify that default-deny blocks inter-namespace communication
kubectl run test-client --rm -it --image=busybox:1.28 --restart=Never -- \
  wget -qO- --timeout=5 http://nginx-web.production.svc.cluster.local
# Expected response: timeout (blocked by default-deny-ingress)

# Verify that the Ingress controller can reach nginx
# (already tested via curl above)
```

## RBAC Test

```bash
kubectl auth can-i get pods --as=system:serviceaccount:production:app-reader -n production
# Expected response: yes

kubectl auth can-i list secrets --as=system:serviceaccount:production:app-reader -n production
# Expected response: no
```

## Resilience Test

```bash
# Delete a pod — it should be recreated by the ReplicaSet
kubectl delete pod -n production -l app=nginx-web
kubectl get pods -n production -l app=nginx-web -w
```

## Monitoring Verification

```bash
# Verify Prometheus resources in the monitoring namespace
kubectl get pods -n monitoring
kubectl get prometheusrule -A
kubectl get servicemonitors -A

# Check Prometheus targets via port-forward
kubectl port-forward -n monitoring svc/kps-kube-prometheus-stack-prometheus 9090:9090
# Visit http://localhost:9090/targets
```

## Grafana Access

```bash
# Password
kubectl get secret grafana-admin-secret -n monitoring \
  -o jsonpath='{.data.admin-password}' | base64 -d

# Port-forward
kubectl port-forward -n monitoring svc/grafana 3000:80
# Visit http://localhost:3000

---

**← [04 — Workloads](04-workloads.md)** | **Back to [README](../README.md)**
```
