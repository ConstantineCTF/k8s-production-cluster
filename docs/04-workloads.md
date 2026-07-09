# 04 — Workload Deployment

## Namespaces and RBAC

```bash
# Apply namespaces and RBAC rules
kubectl apply -f kubernetes/namespace.yaml
```

Creates:
- Namespace `production` (NetworkPolicy `default-deny-ingress`)
- Namespace `monitoring`
- ServiceAccount `app-reader`, Role, and RoleBinding in production

## PostgreSQL StatefulSet

```bash
# Generate a random password, update the manifest, apply
POSTGRES_PASS=$(openssl rand -base64 18)
sed -i "s/change-me-before-apply/$POSTGRES_PASS/" kubernetes/postgres-statefulset.yaml
kubectl apply -f kubernetes/postgres-statefulset.yaml
```

Resources: 1 replica, PVC 10Gi, image postgres:16-alpine, probes configured.

## nginx Web Server

```bash
# Deploy the nginx web server (Deployment + Service + HPA)
kubectl apply -f kubernetes/deployments/nginx-deployment.yaml
```

Deploys:
- **Deployment:** nginx-web, 2 replicas (managed by HPA), nginx:1.27-alpine
- **Service:** nginx-web, NodePort 30080
- **HPA:** nginx-web-hpa, target 70% CPU + 80% memory, min 2, max 6 replicas

## Metrics Server (HPA prerequisite)

```bash
# Install Metrics Server (required for HPA)
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.7.2/components.yaml
```

## StorageClass

```bash
# Configure the local storage provisioner and set it as default
kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.28/deploy/local-path-storage.yaml
kubectl annotate storageclass local-path storageclass.kubernetes.io/is-default-class=true
```

## TLS Certificate and Ingress

```bash
# Create a self-signed certificate and TLS secret, then apply the Ingress
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /tmp/k8s-local-key.pem -out /tmp/k8s-local-cert.pem \
  -subj "/CN=k8s.local/O=k8s-local"
kubectl create secret tls k8s-local-selfsigned-tls \
  -n production --key=/tmp/k8s-local-key.pem --cert=/tmp/k8s-local-cert.pem

kubectl apply -f kubernetes/ingress.yaml
```

## NGINX Ingress Controller

```bash
# Install the NGINX Ingress Controller via Helm and expose it as NodePort
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo update
helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
  -n ingress-nginx --create-namespace
kubectl patch svc -n ingress-nginx ingress-nginx-controller -p \
  '{"spec":{"type":"NodePort"}}'
# Note: The NodePort is assigned automatically by Kubernetes (port in the range 30000-32767).
# To verify the assigned port: kubectl get svc -n ingress-nginx ingress-nginx-controller
```

## NetworkPolicy for Ingress

The `default-deny-ingress` policy blocks the Ingress controller. Allow traffic:

```bash
# Allow traffic from the Ingress controller via a NetworkPolicy
kubectl apply -f kubernetes/networkpolicy-allow-ingress.yaml

---

**← [03 — Monitoring](03-monitoring.md)** | **Next: [05 — Tests and Validation →](05-testing.md)**
```
