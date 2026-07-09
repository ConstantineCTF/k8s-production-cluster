# Runbook: PostgreSQL Unavailable (PostgresDown)

**Severity:** CRITICAL  
**Source:** Prometheus Alert: `PostgresDown`  
**Detection time:** 1 minute  
**Target resolution time:** < 15 minutes  

## Description
PostgreSQL is inaccessible. This impacts all applications that depend on the database.

## Symptoms
- `kubectl exec` to postgres fails
- Applications that depend on PostgreSQL return connection errors
- Prometheus alert: `PostgresDown`

## Resolution Procedure

### Step 1: Check PostgreSQL pod status
```bash
kubectl get pods -n production
kubectl describe pod -n production postgres-0
kubectl logs -n production postgres-0
```

### Step 2: Check service and DNS
```bash
kubectl get svc -n production
# Verify the headless service "postgres" exists

# Test DNS resolution
kubectl run -it --rm dns-test --image=busybox:1.28 --restart=Never -- nslookup postgres.production.svc.cluster.local
```

### Step 3: Test direct connection
```bash
kubectl exec -it -n production postgres-0 -- pg_isready
kubectl exec -it -n production postgres-0 -- psql -U postgres -c "SELECT 1;"
```

### Step 4: Check PVC storage
```bash
kubectl get pvc -n production
kubectl describe pvc postgres-pvc-postgres-0 -n production
```

### Step 5: Check resources
```bash
kubectl top pod postgres-0 -n production
kubectl describe pod postgres-0 -n production | grep -A 5 "Limits\\|Requests"
```

### Step 6: Restart PostgreSQL (if necessary)
```bash
# Restart the StatefulSet
kubectl rollout restart statefulset postgres -n production
kubectl rollout status statefulset postgres -n production

# Wait for the pod to restart
kubectl get pods -n production -w
```

### Step 7: Restore from backup (if data is corrupted)
```bash
# View available backups
ls -lah ~/postgres-backup-*.sql.gz

# Restore the latest backup
gunzip -c ~/postgres-backup-$(date +%Y%m%d).sql.gz | kubectl exec -i -n production postgres-0 -- psql -U postgres
```

## Final verification
```bash
kubectl exec -it -n production postgres-0 -- pg_isready
kubectl exec -it -n production postgres-0 -- psql -U postgres -c "SELECT version();"
./scripts/smoke-tests.sh
```
