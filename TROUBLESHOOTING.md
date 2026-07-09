# Troubleshooting Guide

## 1) Node NotReady

**Causes:** CNI not deployed, kubelet stopped, network between VMs, resource exhaustion.

```bash
# Inspect node and kubelet status
kubectl describe node <node-name>
sudo systemctl status kubelet
kubectl -n kube-system get pods
```

**Solutions:**
- `sudo systemctl restart kubelet`
- Re-deploy Calico: `kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.27.4/manifests/calico.yaml`
- Check disk space and memory on VMs

## 2) Pods on Worker Cannot Reach Service IP (10.96.0.1)

**Symptom:** Pods on k8s-worker timeout trying to connect to ClusterIP services.

**Cause 1:** Calico's IPIP encapsulation fails on multi-VM configurations on a single host.

**Solution 1:** Switch to VXLAN:
```bash
# Switch Calico to VXLAN mode and restart pods
kubectl patch ippool default-ipv4-ippool --type=merge -p \
  '{"spec":{"ipipMode":"Never","vxlanMode":"Always","natOutgoing":true}}'
kubectl delete pod -n kube-system -l k8s-app=calico-node
kubectl delete pod -n kube-system -l k8s-app=kube-proxy --field-selector spec.nodeName=k8s-worker
```

**Cause 2:** An Egress NetworkPolicy with `podSelector: {}` blocks all outgoing traffic to unauthorized destinations, including the API server (10.96.0.1:443). Pods created after the policy is applied cannot authenticate with the API server.

**Solution 2:** Add an egress rule for the API server using `ipBlock` (because the API server uses hostNetwork):
```bash
# Add an egress rule for the API server in the existing policy
kubectl apply -f - <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: production-allow-dns-egress
  namespace: production
spec:
  podSelector: {}
  policyTypes:
  - Egress
  egress:
  - ports:
    - port: 6443
      protocol: TCP
    to:
    - ipBlock:
        cidr: 192.168.1.10/32
  # ... other existing rules ...
EOF
```
**Note:** `namespaceSelector: {}` does not work for hostNetwork pods (API server). Use `ipBlock` with the control node IP.

## 3) Ingress Returns 502/504

**Symptom:** `curl -k https://k8s.local/` returns `502 Bad Gateway` or `504 Gateway Time-out`.

**Cause:** The `default-deny-ingress` NetworkPolicy blocks the ingress controller.

**Solution:** Create an allow rule for the ingress-nginx namespace:
```bash
# Apply the network policy for ingress
kubectl apply -f kubernetes/networkpolicy-allow-ingress.yaml
```

Verify: `curl -k https://192.168.1.10:30635/ -H "Host: k8s.local"`

## 4) Worker Out of Memory (OOM)

**Symptom:** Pods on the worker are killed (OOMKilled) or evicted.

**Cause:** The worker only has 2 GB initially.

**Solution:** Increase RAM in VMware (2 GB -> 4 GB), then reboot the VM.

## 5) Disk Pressure on Worker

**Symptom:** Nodes show DiskPressure, pods stuck, `df -h` shows >80% usage.

**Cause:** The worker only has 20 GB root disk.

**Solution:** Add a second 20 GB disk in VMware and extend LVM:
```bash
# Extend the LVM volume with the new disk
sudo pvcreate /dev/sdb
sudo vgextend ubuntu-vg /dev/sdb
sudo lvextend -l +100%FREE /dev/ubuntu-vg/ubuntu-lv
sudo resize2fs /dev/ubuntu-vg/ubuntu-lv
```

## 6) Swap Reactivates After Reboot

**Symptom:** After reboot, swap is active despite `swapoff -a` and fstab modification.

**Cause:** Ubuntu 26.04 may have a systemd service or duplicate entry in fstab.

**Solution:** Check fstab for duplicate `swap` lines:
```bash
# Disable swap and freeze it in fstab
sudo swapoff -a
sudo sed -i '/ swap / s/^/#/' /etc/fstab
grep swap /etc/fstab
```

## 7) kubeadm Join Fails - CRI Not Running

**Symptom:**
```
[ERROR CRI]: container runtime is not running
```

**Cause:** Containerd is not installed or not started.

**Solution:** Install containerd first:
```bash
# Install and configure containerd
sudo apt install -y containerd
sudo mkdir -p /etc/containerd
containerd config default | sudo tee /etc/containerd/config.toml >/dev/null
sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
sudo systemctl restart containerd && sudo systemctl enable containerd
```

## 8) Join Token Expired

**Symptom:** `kubeadm join` returns a token error.

**Solution:** Generate a new token on the control plane:
```bash
# Generate a new join token
kubeadm token create --print-join-command
```

## 9) Remote kubectl TLS Error

**Symptom:** `kubectl` from the admin workstation returns TLS certificate errors.

**Cause:** The API server certificate does not include the Tailscale IP.

**Solution:** Regenerate the certificate with the Tailscale SAN:
```bash
# Regenerate the certificate with the Tailscale IP
TAILSCALE_IP=$(tailscale ip -4)
sudo rm /etc/kubernetes/pki/apiserver.{crt,key}
sudo kubeadm init phase certs apiserver --apiserver-cert-extra-sans=$TAILSCALE_IP
kubectl -n kube-system delete pod kube-apiserver-k8s-control
sudo sed -i "s/192.168.1.10/$TAILSCALE_IP/g" /etc/kubernetes/admin.conf
cp /etc/kubernetes/admin.conf $HOME/.kube/config
```

## 10) Pod in CrashLoopBackOff

```bash
# Check logs and pod status
kubectl logs <pod> -n <namespace> --previous
kubectl describe pod <pod> -n <namespace>
```

Common causes: missing ConfigMap/Secret, misconfigured probes, missing dependencies.

## 11) DNS Issues

Check CoreDNS:
```bash
# Check CoreDNS status
kubectl get pods -n kube-system -l k8s-app=kube-dns
kubectl logs -n kube-system -l k8s-app=kube-dns
```

Restart if necessary:
```bash
# Restart CoreDNS pods
kubectl delete pod -n kube-system -l k8s-app=kube-dns
```

## 12) Storage Issues

```bash
# Inspect persistent volumes
kubectl get pv,pvc -A
kubectl describe pvc <pvc-name> -n <namespace>
kubectl get storageclass
```

Ensure `local-path` is the default StorageClass:
```bash
# Check the default StorageClass
kubectl get sc
# If not:
kubectl annotate storageclass local-path storageclass.kubernetes.io/is-default-class=true
```

---

## 13) Grafana Init Container Fails (Permission denied)

**Symptom:** Pod in CrashLoopBackOff, init container `init-chown-data` fails with "Permission denied".

**Cause:** The `chown -R 472:472 /var/lib/grafana` fails on the hostPath of the local-path-provisioner.

**Solution:**
1. Disable the init container: `kubectl patch deployment -n monitoring grafana --type json -p '[{"op": "remove", "path": "/spec/template/spec/initContainers"}]'`
2. Fix permissions: `kubectl run fix-grafana-perms --image=busybox -n monitoring --rm -it --restart=Never -- chmod -R 777 /var/lib/grafana`
3. Set `initChownData.enabled: false` in Helm values

---

## 14) NetworkPolicy Blocks Monitoring

**Symptom:** Alertmanager cannot reach Grafana or Prometheus; alerts remain "Not Firing".

**Cause:** The `default-deny-ingress` NetworkPolicy in Calico blocks all incoming traffic in the monitoring namespace.

**Solution:** Create explicit ingress policies:
```bash
# Apply network policies for monitoring
kubectl apply -f monitoring/networkpolicy-allow-ingress.yaml
```

Check applied policies: `kubectl get networkpolicy -n monitoring`

---

## 15) Intermittent API Server Connection

**Symptom:** "TLS handshake timeout" during kubectl commands.

**Cause:** Network instability between the client and the cluster.

**Solution:** Retry the command after a few seconds. Check connectivity with `kubectl cluster-info`.

---

## 16) Calico MTU Error

**Symptom:** In Calico logs: "Failed to set vxlan tunnel device MTU error=invalid argument".

**Cause:** MTU incompatibility between the VXLAN interface and the host network.

**Solution:** Check MTU configuration: `kubectl get ippool default-ipv4-ippool -o yaml`
