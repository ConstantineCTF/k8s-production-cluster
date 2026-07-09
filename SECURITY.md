# Security Guide

## 1) Network Isolation

### NetworkPolicies
The `production` namespace applies `default-deny-ingress` - no incoming traffic is allowed except by explicit permission.

An explicit allow rule (`networkpolicy-allow-ingress.yaml`) allows the ingress controller (namespace `ingress-nginx`) to reach nginx pods on port 80.

PostgreSQL is not exposed to the ingress controller - only the pod-reader RBAC can access it via the headless service.

### WireGuard VPN (Tailscale)
All remote access is exclusively via the Tailscale WireGuard VPN. No ports (22, 6443, etc.) are exposed on the public internet. Tailscale provides:
- End-to-end encrypted connections
- Device authorization and sharing
- No open firewall ports required on the router

## 2) Secret Management

### Current State
- Secrets are stored as base64-encoded values in etcd
- The postgres password is `change-me-before-apply` (must be regenerated before public exposure)
- The Grafana admin password is stored in a Kubernetes Secret (`grafana-admin-secret`)
- No real secrets are committed to the repository (the postgres manifest uses `change-me-before-apply`)

> **TODO:** Regenerate the postgres password with `openssl rand -base64 18` before making the cluster publicly accessible.

### Recommended Improvements

#### etcd Encryption at Rest
Enable encryption for secrets stored in etcd:
```bash
# Create encryption configuration
kubectl create secret generic encryption-config \
  -n kube-system \
  --from-literal=key=$(head -c 32 /dev/urandom | base64)
```

#### External Secrets Operator
For production, integrate with HashiCorp Vault, AWS Secrets Manager, or Azure Key Vault via the External Secrets Operator.

#### Sealed Secrets
For GitOps workflows, use Bitnami Sealed Secrets to encrypt secrets safely in version control:
```bash
# Encrypt a secret with Sealed Secrets
kubeseal --format yaml < secret.yaml > sealed-secret.yaml
```

## 3) RBAC

A minimal RBAC model is defined in `namespace.yaml`:
- ServiceAccount `app-reader` with read-only access to pods, services, ConfigMaps in the `production` namespace
- No cluster-admin access granted to workload service accounts

Verify:
```bash
# Check RBAC permissions
kubectl auth can-i get pods --as=system:serviceaccount:production:app-reader -n production
kubectl auth can-i list secrets --as=system:serviceaccount:production:app-reader -n production
```

## 4) Pod Security

- Resource limits (CPU, memory) are defined for most workloads (nginx, postgres, grafana, prometheus, alertmanager)
- Liveness and readiness probes are configured for postgres and nginx
- Images use specific version tags (not `latest`)

> **Note:** Some system components (cert-manager, calico-kube-controllers, kube-proxy, local-path-provisioner) do not have defined resource limits. These can be added if needed.

## 5) TLS

- **API server:** Self-signed CA with additional SAN for the Tailscale IP (regenerated after Tailscale installation)
- **Ingress:** Self-signed certificate for `k8s.local` created at deployment
- **Grafana ingress:** Separate TLS certificate for `grafana.k8s.local`

## 6) Container Runtime

Containerd 2.2.2 with SystemdCgroup enabled. Uses default seccomp profile.

## 7) Audit Logging (not yet configured)

Enable API server audit logging:
```bash
# Create an audit policy file
# Add --audit-policy-file and --audit-log-path to kube-apiserver manifest
# Monitor critical events: secret access, RBAC changes, privilege escalations
```

## 8) Security Checklist

- [x] NetworkPolicies active (default-deny + specific allow)
- [x] Remote access via WireGuard VPN only
- [x] No hardcoded secrets in the repository
- [x] RBAC with least privilege
- [~] Container resource limits configured (missing cert-manager, kube-proxy, calico, local-path)
- [x] Image versions pinned
- [x] Probes configured for all workloads
- [ ] etcd encryption at rest
- [ ] Audit logging enabled
- [ ] Image scanning (Trivy/Grype)
- [ ] Regular secret rotation
- [ ] kube-bench security audit
