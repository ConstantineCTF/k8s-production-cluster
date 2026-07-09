# Runbook: Pod in CrashLoopBackOff

**Severity:** CRITICAL  
**Source:** Prometheus Alert: `PodCrashLoopBackOff`  
**Detection time:** 5 minutes  
**Target resolution time:** < 10 minutes  

## Description
One or more pods are in CrashLoopBackOff — they keep restarting without being able to start correctly.

## Symptoms
- `kubectl get pods` shows `CrashLoopBackOff` or `Error`
- The pod has restarted multiple times (`RESTARTS` > 3)
- Prometheus alert: `PodCrashLoopBackOff`

## Resolution Procedure

### Step 1: Identify the problematic pod
```bash
kubectl get pods -n <namespace>
kubectl describe pod -n <namespace> <pod-name>
```

### Step 2: Examine pod logs
```bash
kubectl logs -n <namespace> <pod-name> --previous
kubectl logs -n <namespace> <pod-name>
```

### Step 3: Check available resources
```bash
# Check node resources
kubectl describe node <node-name> | grep -A 10 "Allocated resources"

# Check quotas
kubectl describe resourcequota production-quota -n production
```

### Step 4: Check health probes
```bash
# Check if the issue comes from probes
kubectl describe pod -n <namespace> <pod-name> | grep -A 20 "Liveness\\|Readiness\\|Startup"

# If the probe is misconfigured:
# 1. Adjust the path, port, or delay
# 2. Verify the endpoint exists in the container
```

### Step 5: Solutions by common cause
| Cause | Symptom | Solution |
|-------|---------|----------|
| Image not found | `ErrImagePull` | Check the image name and tag |
| Insufficient resources | `OOMKilled` | Increase memory limits |
| Misconfigured probe | `Liveness probe failed` | Check the endpoint and port |
| Missing ConfigMap/Secret | `configmap "..." not found` | Verify ConfigMaps exist |
| Port already in use | `port already allocated` | Change port, restart the pod |

### Step 6: Advanced resolution
```bash
# Delete the pod so it gets recreated automatically
kubectl delete pod -n <namespace> <pod-name>

# If the issue persists, scale to 0 then scale up
kubectl scale deployment -n <namespace> <deployment-name> --replicas=0
kubectl scale deployment -n <namespace> <deployment-name> --replicas=<desired-count>
```

## Final verification
```bash
kubectl get pods -n <namespace>
kubectl describe pod -n <namespace> <pod-name> | grep "State:"
```
