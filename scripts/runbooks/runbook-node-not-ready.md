# Runbook: Kubernetes Node Not Ready (NodeNotReady)

**Severity:** CRITICAL  
**Source:** Prometheus Alert: `NodeNotReady`  
**Detection time:** 5 minutes  
**Target resolution time:** < 15 minutes  

## Description
A Kubernetes node has been in NotReady state for more than 5 minutes. Pods on this node are no longer accessible.

## Symptoms
- `kubectl get nodes` shows the node in `NotReady` status
- Prometheus `NodeNotReady` alerts are triggered
- Pods on the node transition to `Unknown` or `Pending` status

## Resolution Procedure

### Step 1: Check node status
```bash
kubectl describe node <node-name>
kubectl get events -n kube-system | grep <node-name>
```

### Step 2: SSH to the node and check services
```bash
ssh kube@<node-ip>
sudo systemctl status kubelet
sudo journalctl -u kubelet --no-pager -n 100
sudo systemctl status containerd
```

### Step 3: Restart services if necessary
```bash
sudo systemctl restart containerd
sudo systemctl restart kubelet
```

### Step 4: Check Calico networking
```bash
kubectl get pods -n kube-system | grep calico
kubectl logs -n kube-system -l k8s-app=calico-node --tail=50
```

### Step 5: Force node restart if previous steps fail
```bash
# On the control node, drain the node
kubectl cordon <node-name>
kubectl drain <node-name> --ignore-daemonsets --delete-emptydir-data

# On the node after restart
kubectl uncordon <node-name>
```

### Step 6: Verify resolution
```bash
kubectl get nodes
kubectl get pods -A -o wide | grep <node-name>
./scripts/smoke-tests.sh
```

## Post-mortem
- Record the identified root cause
- Check if any system modifications were made
- Update documentation if a new cause is discovered
