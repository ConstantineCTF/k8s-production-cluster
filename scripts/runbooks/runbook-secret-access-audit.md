# Runbook: Unauthorized Secret Access (SecretAccessAudit)

**Severity:** WARNING  
**Source:** Prometheus Alert: `SecretAccessAudit`  
**Detection time:** 5 minutes  
**Response required:** < 15 minutes  

## Description
An abnormally high number of Kubernetes secret accesses has been detected. This may indicate malicious activity or a configuration issue.

## Symptoms
- More than 5 requests/sec to secrets via the API
- `SecretAccessAudit` alert triggered

## Investigation Procedure

### Step 1: Identify suspicious requests
```bash
# View recent audit logs regarding secrets
tail -100 /var/log/kubernetes/audit.log | grep '"resource":"secrets"'

# Analyze the most frequent accesses
grep '"resource":"secrets"' /var/log/kubernetes/audit.log | \
  jq -r '[.user.username, .verb, .objectRef.namespace, .objectRef.name] | @tsv' | \
  sort | uniq -c | sort -rn | head -20
```

### Step 2: Check which ServiceAccount/User is accessing secrets
```bash
# Analyze the audit file
cat /var/log/kubernetes/audit.log | grep "secrets" | \
  jq -r '.user.username' | sort | uniq -c | sort -rn | head -10
```

### Step 3: Check RoleBindings/ClusterRoleBindings
```bash
kubectl get clusterrolebinding -A
kubectl get rolebinding -A

# Check who has access to secrets
kubectl auth can-i list secrets --as=system:serviceaccount:<namespace>:<sa-name> -n <namespace>
```

### Step 4: Corrective actions
```bash
# If a ServiceAccount has too many permissions:
kubectl edit rolebinding <name> -n <namespace>

# If an external user is accessing secrets:
# Revoke access in RBAC
kubectl delete clusterrolebinding <name>
```

### Step 5: Check cert-manager (common cause of legitimate access)
```bash
kubectl logs -n cert-manager -l app.kubernetes.io/name=cert-manager --tail=50
# cert-manager accesses TLS secrets — this is normal
```

## Post-mortem
- Document the ServiceAccount or user that triggered the alert
- Verify whether it was legitimate access
- If yes: adjust the alert threshold
- If no: revoke permissions and perform a security audit
