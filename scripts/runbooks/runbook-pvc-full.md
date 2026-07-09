# Runbook: Persistent Volume Full (PersistentVolumeFull)

**Severity:** WARNING → CRITICAL  
**Source:** Prometheus Alert: `PersistentVolumeFull` / `PersistentVolumeFullCritical`  
**Detection time:** 5 minutes (warning), 2 minutes (critical)  
**Target resolution time:** < 30 minutes  

## Description
A PVC is approaching its maximum capacity. Applications may crash if the disk is full.

## Symptoms
- `PersistentVolumeFull` (>85%) or `PersistentVolumeFullCritical` (>95%) alerts
- Applications report "disk full" or "no space left on device"

## Resolution Procedure

### Step 1: Identify the problematic PVC
```bash
kubectl get pvc -A
# View usage
kubectl describe pvc <pvc-name> -n <namespace> | grep "Used By\\|Status\\|Capacity"
```

### Step 2: Clean up unnecessary data
```bash
# For PostgreSQL: Vacuum logs and old transactions
kubectl exec -n production postgres-0 -- psql -U postgres -c "VACUUM FULL;"
kubectl exec -n production postgres-0 -- psql -U postgres -c "SELECT pg_size_pretty(pg_database_size(current_database()));"

# For Prometheus/Grafana: Check retention
kubectl get pods -n monitoring
kubectl exec -n monitoring prometheus-xxx -- wget -qO- 'http://localhost:9090/api/v1/admin/tsdb/delete_series?match[]=__name__=~".*"'
```

### Step 3: Expand the PVC (if the StorageClass allows it)
```bash
# Check if the PVC can be expanded
kubectl get storageclass local-path -o yaml | grep allowVolumeExpansion

# Modify the PVC size
kubectl edit pvc <pvc-name> -n <namespace>
# Change: spec.resources.requests.storage: 10Gi → 20Gi

# Verify the PVC was expanded
kubectl get pvc <pvc-name> -n <namespace>
```

### Step 4: Add a second disk (workaround)
```bash
# For PostgreSQL: Add a tablespace on a new volume
kubectl exec -n production postgres-0 -- psql -U postgres -c "CREATE TABLESPACE secondary LOCATION '/mnt/extra';"
kubectl exec -n production postgres-0 -- psql -U postgres -c "ALTER DATABASE postgres SET TABLESPACE secondary;"
```

## Final verification
```bash
kubectl describe pvc <pvc-name> -n <namespace>
kubectl exec -n production postgres-0 -- df -h
```
