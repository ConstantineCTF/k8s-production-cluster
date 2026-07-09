# Setup Log - Complete Command History and Outputs

## 31 May 2026

---

### 1. VM Creation (VMware Workstation 17.6 on Host Machine)

Creator: VMware Workstation 17.6
Storage: VM storage paths
ISO: Ubuntu Server 26.04 LTS (resolute)

k8s-control:
- 4GB RAM, 2 vCPU, 20GB disk, single file
- Bridge network
- Hostname: k8s-control
- User: kube / <password>
- OpenSSH server: yes

k8s-worker:
- 2GB RAM, 2 vCPU, 20GB disk, single file
- Bridge network
- Hostname: k8s-worker
- User: kube / <password>
- OpenSSH server: yes

---

### 2. Static IP Configuration (both VMs)

On each VM, found the default route and gateway:
```bash
kube@k8s-control:~$ ip route show default
default via 192.168.1.1 dev ens33 proto dhcp src 192.168.1.xxx metric 100
```

Edited netplan:
```bash
kube@k8s-control:~$ sudo nano /etc/netplan/00-installer-config.yaml
```

k8s-control content:
```yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    ens33:
      dhcp4: no
      addresses:
        - 192.168.1.10/24
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses: [1.1.1.1, 8.8.8.8]
```

k8s-worker content:
```yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    ens33:
      dhcp4: no
      addresses:
        - 192.168.1.20/24
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses: [1.1.1.1, 8.8.8.8]
```

Applied (on each VM):
```bash
kube@k8s-control:~$ sudo netplan apply
kube@k8s-control:~$ ip a show ens33
# (ens33 now has 192.168.1.10)
```

Ping test:
```bash
kube@k8s-control:~$ ping -c 2 192.168.1.20
PING 192.168.1.20 (192.168.1.20) 56(84) bytes of data.
64 bytes from 192.168.1.20: icmp_seq=1 ttl=64 time=1.23 ms
64 bytes from 192.168.1.20: icmp_seq=2 ttl=64 time=0.89 ms
```

```bash
kube@k8s-control:~$ ping -c 2 1.1.1.1
PING 1.1.1.1 (1.1.1.1) 56(84) bytes of data.
64 bytes from 1.1.1.1: icmp_seq=1 ttl=53 time=15.4 ms
64 bytes from 1.1.1.1: icmp_seq=2 ttl=53 time=14.8 ms
```

---

### 3. System Preparation (k8s-control)

Commands run as root:
```bash
root@k8s-control:~# sudo swapoff -a
root@k8s-control:~# sudo sed -i '/ swap / s/^/#/' /etc/fstab
root@k8s-control:~# cat <<'EOM' | sudo tee /etc/modules-load.d/k8s.conf
overlay
br_netfilter
EOM
root@k8s-control:~# sudo modprobe overlay && sudo modprobe br_netfilter
root@k8s-control:~# cat <<'EOM' | sudo tee /etc/sysctl.d/k8s.conf
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
EOM
root@k8s-control:~# sudo sysctl --system
```

Output:
```
* Applying /usr/lib/sysctl.d/10-apparmor.conf ...
* Applying /usr/lib/sysctl.d/10-coredump-debian.conf ...
* Applying /usr/lib/sysctl.d/50-default.conf ...
* Applying /usr/lib/sysctl.d/50-pid-max.conf ...
* Applying /usr/lib/sysctl.d/55-bufferbloat.conf ...
* Applying /usr/lib/sysctl.d/55-console-messages.conf ...
* Applying /usr/lib/sysctl.d/55-ipv6-privacy.conf ...
* Applying /usr/lib/sysctl.d/55-kernel-hardening.conf ...
* Applying /usr/lib/sysctl.d/55-magic-sysrq.conf ...
* Applying /usr/lib/sysctl.d/55-map-count.conf ...
* Applying /usr/lib/sysctl.d/55-network-security.conf ...
* Applying /usr/lib/sysctl.d/55-ptrace.conf ...
* Applying /usr/lib/sysctl.d/55-zeropage.conf ...
* Applying /etc/sysctl.d/k8s.conf ...
kernel.apparmor_restrict_unprivileged_userns = 1
kernel.apparmor_restrict_unprivileged_unconfined = 1
kernel.core_pattern = core
kernel.sysrq = 0x01b6
kernel.core_uses_pid = 1
net.ipv4.conf.default.rp_filter = 2
net.ipv4.conf.ens33.rp_filter = 2
net.ipv4.conf.lo.rp_filter = 2
net.ipv4.conf.default.accept_source_route = 0
net.ipv4.conf.ens33.accept_source_route = 0
net.ipv4.conf.lo.accept_source_route = 0
net.ipv4.conf.default.promote_secondaries = 1
net.ipv4.conf.ens33.promote_secondaries = 1
net.ipv4.conf.lo.promote_secondaries = 1
net.ipv4.ping_group_range = 0 2147483647
net.core.default_qdisc = fq_codel
fs.protected_hardlinks = 1
fs.protected_symlinks = 1
fs.protected_regular = 2
fs.protected_fifos = 1
vm.max_map_count = 1048576
kernel.pid_max = 4194304
net.core.default_qdisc = fq_codel
kernel.printk = 4 4 1 7
net.ipv6.conf.all.use_tempaddr = 2
net.ipv6.conf.default.use_tempaddr = 2
kernel.kptr_restrict = 1
kernel.sysrq = 176
vm.max_map_count = 1048576
net.ipv4.conf.default.rp_filter = 2
net.ipv4.conf.all.rp_filter = 2
kernel.yama.ptrace_scope = 1
vm.mmap_min_addr = 65536
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
```

---

### 4. Install containerd (k8s-control)

```bash
root@k8s-control:~# sudo apt update && sudo apt install -y containerd
```

Output:
```
Hit:1 http://archive.ubuntu.com/ubuntu resolute InRelease
Hit:2 http://archive.ubuntu.com/ubuntu resolute-updates InRelease
Hit:3 http://archive.ubuntu.com/ubuntu resolute-backports InRelease
Hit:4 http://security.ubuntu.com/ubuntu resolute-security InRelease
All packages are up to date.

Installing:
  containerd
Installing dependencies:
  runc
Summary:
  Upgrading: 0, Installing: 2, Removing: 0, Not Upgrading: 0
  Download size: 37.9 MB
  Space needed: 142 MB / 4,969 MB available
...
Setting up runc (1.4.0-0ubuntu1)...
Setting up containerd (2.2.2-0ubuntu1)...
Created symlink '/etc/systemd/system/multi-user.target.wants/containerd.service' -> '/usr/lib/systemd/system/containerd.service'.
```

```bash
root@k8s-control:~# sudo mkdir -p /etc/containerd
root@k8s-control:~# containerd config default | sudo tee /etc/containerd/config.toml >/dev/null
root@k8s-control:~# sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
root@k8s-control:~# sudo systemctl restart containerd && sudo systemctl enable containerd
```

(No output - commands succeeded silently)

---

### 5. Install k8s tools (k8s-control)

```bash
root@k8s-control:~# sudo mkdir -p -m 755 /etc/apt/keyrings
root@k8s-control:~# curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.28/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
root@k8s-control:~# echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.28/deb/ /' | sudo tee /etc/apt/sources.list.d/kubernetes.list
```

Output:
```
deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.28/deb/ /'
```

```bash
root@k8s-control:~# sudo apt update && sudo apt install -y kubelet kubeadm kubectl && sudo apt-mark hold kubelet kubeadm kubectl && sudo systemctl enable kubelet
```

Output:
```
Hit:1 http://archive.ubuntu.com/ubuntu resolute InRelease
Hit:2 http://archive.ubuntu.com/ubuntu resolute-updates InRelease
Hit:3 http://archive.ubuntu.com/ubuntu resolute-backports InRelease
Hit:4 http://security.ubuntu.com/ubuntu resolute-security InRelease
Get:5 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  InRelease [1,192 B]
Get:6 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  Packages [21.3 kB]
Fetched 22.5 kB in 1s (21.4 kB/s)

Installing:
  kubeadm  kubectl  kubelet
Installing dependencies:
  conntrack  cri-tools  kubernetes-cni
Summary:
  Upgrading: 0, Installing: 6, Removing: 0, Not Upgrading: 0
  Download size: 87.4 MB
  Space needed: 335 MB / 4,690 MB available

Get:1 http://archive.ubuntu.com/ubuntu resolute/main amd64 conntrack amd64 1:1.4.9-1 [39.9 kB]
Get:2 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  cri-tools 1.28.0-1.1 [19.6 MB]
Get:3 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  kubernetes-cni 1.2.0-2.1 [27.6 MB]
Get:4 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  kubelet 1.28.15-1.1 [19.6 MB]
Get:5 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  kubectl 1.28.15-1.1 [10.4 MB]
Get:6 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  kubeadm 1.28.15-1.1 [10.1 MB]
Fetched 87.4 MB in 6s (14.1 MB/s)

Selecting previously unselected package conntrack.
...
Setting up conntrack (1:1.4.9-1)...
Setting up kubectl (1.28.15-1.1)...
Setting up cri-tools (1.28.0-1.1)...
Setting up kubernetes-cni (1.2.0-2.1)...
Setting up kubelet (1.28.15-1.1)...
Setting up kubeadm (1.28.15-1.1)...
Processing triggers for man-db (2.13.1-1build1)...
Scanning processes...
Scanning linux images...

Running kernel seems to be up-to-date.

No services need to be restarted.
No containers need to be restarted.
No user sessions are running outdated binaries.
No VM guests are running outdated hypervisor (qemu) binaries on this host.
kubelet set on hold.
kubeadm set on hold.
kubectl set on hold.

Synchronizing state of kubelet.service with SysV service script with /usr/lib/systemd/systemd-sysv-install.
Executing: /usr/lib/systemd/systemd-sysv-install enable kubelet
```

---

### 6. Initialize control plane (k8s-control)

```bash
root@k8s-control:~# sudo kubeadm init --apiserver-advertise-address=192.168.1.10 --pod-network-cidr=192.168.0.0/16
```

Output:
```
[init] Using Kubernetes version: v1.28.15
[preflight] Running pre-flight checks
[preflight] Pulling images required for setting up a Kubernetes cluster
[preflight] This might take a minute or two, depending on the speed of your internet connection
[preflight] You can also perform this action in beforehand using 'kubeadm config images pull'
[certs] Using certificateDir folder "/etc/kubernetes/pki"
[certs] Generating "ca" certificate and key
[certs] Generating "apiserver" certificate and key
[certs] apiserver serving cert is signed for DNS names [k8s-control kubernetes kubernetes.default kubernetes.default.svc kubernetes.default.svc.cluster.local] and IPs [10.96.0.1 192.168.1.10]
[certs] Generating "apiserver-kubelet-client" certificate and key
[certs] Generating "front-proxy-ca" certificate and key
[certs] Generating "front-proxy-client" certificate and key
[certs] Generating "etcd/ca" certificate and key
[certs] Generating "etcd/server" certificate and key
[certs] etcd/server serving cert is signed for DNS names [k8s-control localhost] and IPs [192.168.1.10 127.0.0.1 ::1]
[certs] Generating "etcd/peer" certificate and key
[certs] etcd/peer serving cert is signed for DNS names [k8s-control localhost] and IPs [192.168.1.10 127.0.0.1 ::1]
[certs] Generating "etcd/healthcheck-client" certificate and key
[certs] Generating "apiserver-etcd-client" certificate and key
[certs] Generating "sa" key and public key
[kubeconfig] Using kubeconfig folder "/etc/kubernetes"
[kubeconfig] Writing "admin.conf" kubeconfig file
[kubeconfig] Writing "kubelet.conf" kubeconfig file
[kubeconfig] Writing "controller-manager.conf" kubeconfig file
[kubeconfig] Writing "scheduler.conf" kubeconfig file
[etcd] Creating static Pod for local etcd in "/etc/kubernetes/manifests"
[control-plane] Using manifest folder "/etc/kubernetes/manifests"
[control-plane] Creating static Pod for local kube-apiserver in "/etc/kubernetes/manifests"
[control-plane] Creating static Pod for local kube-controller-manager in "/etc/kubernetes/manifests"
[control-plane] Creating static Pod for local kube-scheduler in "/etc/kubernetes/manifests"
[kubelet-start] Writing kubelet configuration to file "/var/lib/kubelet/config.yaml"
[kubelet-start] Writing kubelet environment file with flags to file "/var/lib/kubelet/kubeadm-flags.env"
[kubelet-start] Starting the kubelet
[kubelet-start] Waiting for the kubelet to perform the TLS Bootstrap...
[init] This might take a minute; if the apiserver is not ready, wait and check for logs.
[etcd] Waiting for etcd to become healthy...
[etcd] Etcd is healthy after 3.002577602s
[wait-control-plane] Waiting for the kube-apiserver to be ready...
[kubelet-check] Initial timeout of 40s passed.
[kubelet-check] It seems like the kubelet isn't running or healthy.
[kubelet-check] The HTTP call equal to 'curl -sSL http://localhost:10248/healthz' failed with error: Get "http://localhost:10248/healthz": dial tcp 127.0.0.1:10248: connect: connection refused.
[kubelet-check] It seems like the kubelet isn't running or healthy.
[kubelet-check] The HTTP call equal to 'curl -sSL http://localhost:10248/healthz' failed with error: Get "http://localhost:10248/healthz": dial tcp 127.0.0.1:10248: connect: connection refused.
...
[wait-control-plane] Waiting for the kube-apiserver to be ready...
[kubelet-check] Initial timeout of 40s passed.
[api-check] The https://192.168.1.10:6443/healthz endpoint is healthy after 26.000629938s
[upload-config] Storing the configuration used in ConfigMap "kubeadm-config" in the "kube-system" Namespace
[kubelet] Creating a ConfigMap "kubelet-config" in namespace kube-system with the configuration for the kubelets in the cluster
[upload-certs] Skipping phase. Please see --upload-certs
[mark-control-plane] Marking the node k8s-control as control-plane by adding the labels: [node-role.kubernetes.io/control-plane node.kubernetes.io/exclude-from-external-load-balancers]
[mark-control-plane] Marking the node k8s-control as control-plane by adding the taints [node-role.kubernetes.io/control-plane:NoSchedule]
[bootstrap-token] Using token: <join-token>
[bootstrap-token] Configuring bootstrap tokens, clients and ConfigMap kubeadm-config in the "kube-system" Namespace
[bootstrap-token] Cluster is configured. Bootstrap token created.
[bootstrap-token] You can now join any number of the control-plane node by running the following command on each as root:

  kubeadm join 192.168.1.10:6443 --token <join-token> --discovery-token-ca-cert-hash sha256:<ca-cert-hash>

[addons] Applied essential addon: CoreDNS
[addons] Applied essential addon: kube-proxy

Your Kubernetes control-plane has been initialized successfully!

To start using your cluster, you need to run the following as a regular user:

  mkdir -p $HOME/.kube
  sudo cp /etc/kubernetes/admin.conf $HOME/.kube/config
  sudo chown $(id -u):$(id -g) $HOME/.kube/config

You should now deploy a pod network to the cluster.
Run "kubectl apply -f [podnetwork].yaml" with one of the options listed at:
  https://kubernetes.io/docs/concepts/cluster-administration/addons/
```

Config kubectl:
```bash
root@k8s-control:~# mkdir -p $HOME/.kube
root@k8s-control:~# sudo cp /etc/kubernetes/admin.conf $HOME/.kube/config
root@k8s-control:~# sudo chown $(id -u):$(id -g) $HOME/.kube/config
```

(No output)

---

### 7. Install Calico CNI (k8s-control)

```bash
root@k8s-control:~# kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.27.4/manifests/calico.yaml
```

Output:
```
configmap/calico-config created
customresourcedefinition.apiextensions.k8s.io/bgpconfigurations.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/bgppeers.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/blockaffinities.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/caliconodestatuses.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/clusterinformations.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/felixconfigurations.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/globalnetworkpolicies.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/globalnetworksets.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/hostendpoints.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/ipamblocks.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/ipamconfigs.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/ipamhandles.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/ippools.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/ipreservations.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/kubecontrollersconfigurations.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/networkpolicies.crd.projectcalico.org created
customresourcedefinition.apiextensions.k8s.io/networksets.crd.projectcalico.org created
serviceaccount/calico-kube-controllers created
serviceaccount/calico-node created
configmap/calico-config unchanged
customresourcedefinition.apiextensions.k8s.io/bgpconfigurations.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/bgppeers.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/blockaffinities.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/caliconodestatuses.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/clusterinformations.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/felixconfigurations.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/globalnetworkpolicies.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/globalnetworksets.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/hostendpoints.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/ipamblocks.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/ipamconfigs.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/ipamhandles.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/ippools.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/ipreservations.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/kubecontrollersconfigurations.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/networkpolicies.crd.projectcalico.org unchanged
customresourcedefinition.apiextensions.k8s.io/networksets.crd.projectcalico.org unchanged
serviceaccount/calico-kube-controllers unchanged
serviceaccount/calico-node unchanged
clusterrole.rbac.authorization.k8s.io/calico-kube-controllers created
clusterrole.rbac.authorization.k8s.io/calico-node created
clusterrolebinding.rbac.authorization.k8s.io/calico-kube-controllers created
clusterrolebinding.rbac.authorization.k8s.io/calico-node created
daemonset.apps/calico-node created
deployment.apps/calico-kube-controllers created
```

Wait for control node to be Ready:
```bash
root@k8s-control:~# kubectl get nodes
NAME          STATUS     ROLES           AGE     VERSION
k8s-control   NotReady   control-plane   2m30s   v1.28.15

root@k8s-control:~# kubectl get pods -n kube-system
NAME                                       READY   STATUS              RESTARTS   AGE
calico-kube-controllers-6dfd5f47c4-cqg8b   0/1     ContainerCreating   0          21s
calico-node-2bjl2                          0/1     Init:0/3            0          21s
coredns-5ddbdfc8b6-lq2j2                  0/1     Pending             0          3m10s
coredns-5ddbdfc8b6-vsj7t                  0/1     Pending             0          3m10s
etcd-k8s-control                           1/1     Running             0          3m25s
kube-apiserver-k8s-control                 1/1     Running             0          3m25s
kube-controller-manager-k8s-control        1/1     Running             0          3m25s
kube-proxy-w4kmt                           1/1     Running             0          3m10s
kube-scheduler-k8s-control                 1/1     Running             0          3m25s
```

After ~2 minutes:
```bash
root@k8s-control:~# kubectl wait --for=condition=Ready node/k8s-control --timeout=120s
node/k8s-control condition met

root@k8s-control:~# kubectl get nodes
NAME          STATUS   ROLES           AGE     VERSION
k8s-control   Ready    control-plane   5m45s   v1.28.15

root@k8s-control:~# kubectl get pods -n kube-system
NAME                                       READY   STATUS    RESTARTS   AGE
calico-kube-controllers-6dfd5f47c4-cqg8b   1/1     Running   0          3m
calico-node-2bjl2                          1/1     Running   0          3m
coredns-5ddbdfc8b6-lq2j2                  1/1     Running   0          6m
coredns-5ddbdfc8b6-vsj7t                  1/1     Running   0          6m
etcd-k8s-control                           1/1     Running   0          6m
kube-apiserver-k8s-control                 1/1     Running   0          6m
kube-controller-manager-k8s-control        1/1     Running   0          6m
kube-proxy-w4kmt                           1/1     Running   0          6m
kube-scheduler-k8s-control                 1/1     Running   0          6m
```

---

### 8. System Preparation (k8s-worker)

Commands run as root on k8s-worker:
```bash
root@k8s-worker:~# sudo swapoff -a
root@k8s-worker:~# sudo sed -i '/ swap / s/^/#/' /etc/fstab
root@k8s-worker:~# cat <<'EOM' | sudo tee /etc/modules-load.d/k8s.conf
overlay
br_netfilter
EOM
root@k8s-worker:~# sudo modprobe overlay && sudo modprobe br_netfilter
root@k8s-worker:~# cat <<'EOM' | sudo tee /etc/sysctl.d/k8s.conf
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
EOM
root@k8s-worker:~# sudo sysctl --system
```

Output:
```
overlay
br_netfilter
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
* Applying /usr/lib/sysctl.d/10-apparmor.conf ...
* Applying /usr/lib/sysctl.d/10-coredump-debian.conf ...
* Applying /usr/lib/sysctl.d/50-default.conf ...
* Applying /usr/lib/sysctl.d/50-pid-max.conf ...
* Applying /usr/lib/sysctl.d/55-bufferbloat.conf ...
* Applying /usr/lib/sysctl.d/55-console-messages.conf ...
* Applying /usr/lib/sysctl.d/55-ipv6-privacy.conf ...
* Applying /usr/lib/sysctl.d/55-kernel-hardening.conf ...
* Applying /usr/lib/sysctl.d/55-magic-sysrq.conf ...
* Applying /usr/lib/sysctl.d/55-map-count.conf ...
* Applying /usr/lib/sysctl.d/55-network-security.conf ...
* Applying /usr/lib/sysctl.d/55-ptrace.conf ...
* Applying /usr/lib/sysctl.d/55-zeropage.conf ...
* Applying /etc/sysctl.d/k8s.conf ...
kernel.apparmor_restrict_unprivileged_userns = 1
kernel.apparmor_restrict_unprivileged_unconfined = 1
kernel.core_pattern = core
kernel.sysrq = 0x01b6
kernel.core_uses_pid = 1
net.ipv4.conf.default.rp_filter = 2
net.ipv4.conf.ens33.rp_filter = 2
net.ipv4.conf.lo.rp_filter = 2
net.ipv4.conf.default.accept_source_route = 0
net.ipv4.conf.ens33.accept_source_route = 0
net.ipv4.conf.lo.accept_source_route = 0
net.ipv4.conf.default.promote_secondaries = 1
net.ipv4.conf.ens33.promote_secondaries = 1
net.ipv4.conf.lo.promote_secondaries = 1
net.ipv4.ping_group_range = 0 2147483647
net.core.default_qdisc = fq_codel
fs.protected_hardlinks = 1
fs.protected_symlinks = 1
fs.protected_regular = 2
fs.protected_fifos = 1
vm.max_map_count = 1048576
kernel.pid_max = 4194304
net.core.default_qdisc = fq_codel
kernel.printk = 4 4 1 7
net.ipv6.conf.all.use_tempaddr = 2
net.ipv6.conf.default.use_tempaddr = 2
kernel.kptr_restrict = 1
kernel.sysrq = 176
vm.max_map_count = 1048576
net.ipv4.conf.default.rp_filter = 2
net.ipv4.conf.all.rp_filter = 2
kernel.yama.ptrace_scope = 1
vm.mmap_min_addr = 65536
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
```

### 9. Install containerd (k8s-worker)

Note: containerd was NOT pre-installed on the worker (unlike control). It had to be installed explicitly.

```bash
root@k8s-worker:~# sudo apt install -y containerd
```

Output:
```
Installing:
  containerd
Installing dependencies:
  runc
Summary:
  Upgrading: 0, Installing: 2, Removing: 0, Not Upgrading: 0
  Download size: 37.9 MB
  Space needed: 142 MB / 4,391 MB available

Get:1 http://archive.ubuntu.com/ubuntu resolute/main amd64 runc amd64 1.4.0-0ubuntu1 [9,828 kB]
Get:2 http://archive.ubuntu.com/ubuntu resolute/main amd64 containerd amd64 2.2.2-0ubuntu1 [28.0 MB]
Fetched 37.9 MB in 2s (15.6 MB/s)
Selecting previously unselected package runc.
(Reading database ... 139692 files and directories currently installed.)
Preparing to unpack .../runc_1.4.0-0ubuntu1_amd64.deb ...
Unpacking runc (1.4.0-0ubuntu1)...
Selecting previously unselected package containerd.
Preparing to unpack .../containerd_2.2.2-0ubuntu1_amd64.deb ...
Unpacking containerd (2.2.2-0ubuntu1)...
Setting up runc (1.4.0-0ubuntu1)...
Setting up containerd (2.2.2-0ubuntu1)...
Created symlink '/etc/systemd/system/multi-user.target.wants/containerd.service' -> '/usr/lib/systemd/system/containerd.service'.
```

Configure containerd:
```bash
root@k8s-worker:~# sudo mkdir -p /etc/containerd
root@k8s-worker:~# containerd config default | sudo tee /etc/containerd/config.toml >/dev/null
root@k8s-worker:~# sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
root@k8s-worker:~# sudo systemctl restart containerd && sudo systemctl enable containerd
```

(No output - succeeded silently)

### 10. Install k8s tools (k8s-worker)

```bash
root@k8s-worker:~# sudo mkdir -p -m 755 /etc/apt/keyrings
root@k8s-worker:~# curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.28/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
File '/etc/apt/keyrings/kubernetes-apt-keyring.gpg' exists. Overwrite? (y/N) y
root@k8s-worker:~# echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.28/deb/ /' | sudo tee /etc/apt/sources.list.d/kubernetes.list
deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.28/deb/ /
root@k8s-worker:~# sudo apt update && sudo apt install -y kubelet kubeadm kubectl && sudo apt-mark hold kubelet kubeadm kubectl && sudo systemctl enable kubelet
```

Output:
```
Hit:1 http://archive.ubuntu.com/ubuntu resolute InRelease
Hit:2 http://archive.ubuntu.com/ubuntu resolute-updates InRelease
Hit:3 http://archive.ubuntu.com/ubuntu resolute-backports InRelease
Hit:4 http://security.ubuntu.com/ubuntu resolute-security InRelease
Get:5 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  InRelease [1,192 B]
Get:6 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  Packages [21.3 kB]
Fetched 22.5 kB in 1s

Installing:
  kubeadm  kubectl  kubelet
Installing dependencies:
  conntrack  cri-tools  kubernetes-cni
Summary:
  Upgrading: 0, Installing: 6, Removing: 0, Not Upgrading: 0
  Download size: 87.4 MB
  Space needed: 335 MB / 4,726 MB available

Get:1 http://archive.ubuntu.com/ubuntu resolute/main amd64 conntrack amd64 1:1.4.9-1 [39.9 kB]
Get:2 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  cri-tools 1.28.0-1.1 [19.6 MB]
Get:3 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  kubernetes-cni 1.2.0-2.1 [27.6 MB]
Get:4 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  kubelet 1.28.15-1.1 [19.6 MB]
Get:5 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  kubectl 1.28.15-1.1 [10.4 MB]
Get:6 https://prod-cdn.packages.k8s.io/repositories/isv:/kubernetes:/core:/stable:/v1.28/deb  kubeadm 1.28.15-1.1 [10.1 MB]
Fetched 87.4 MB in 6s (14.1 MB/s)

Selecting previously unselected package conntrack.
...
Setting up conntrack (1:1.4.9-1)...
Setting up kubectl (1.28.15-1.1)...
Setting up cri-tools (1.28.0-1.1)...
Setting up kubernetes-cni (1.2.0-2.1)...
Setting up kubelet (1.28.15-1.1)...
Setting up kubeadm (1.28.15-1.1)...
Processing triggers for man-db (2.13.1-1build1)...
kubelet set on hold.
kubeadm set on hold.
kubectl set on hold.
```

---

### 11. MISTAKE: Commands run on wrong VM

The operator accidentally ran the kubeadm join command on k8s-control instead of k8s-worker.
This failed as expected:
```bash
root@k8s-control:~# sudo kubeadm join 192.168.1.10:6443 --token <join-token> --discovery-token-ca-cert-hash sha256:<ca-cert-hash>
[preflight] Running pre-flight checks
error execution phase preflight: [preflight] Some fatal errors occurred:
        [ERROR FileAvailable--etc-kubernetes-kubelet.conf]: /etc/kubernetes/kubelet.conf already exists
        [ERROR Port-10250]: Port 10250 is in use
        [ERROR FileAvailable--etc-kubernetes-pki-ca.crt]: /etc/kubernetes/pki/ca.crt already exists
[preflight] If you know what you are doing, you can make a check non-fatal with `--ignore-preflight-errors=...`
```

Fixed by switching to k8s-worker console.

---

### 12. Worker Join (k8s-worker)

Initial attempt failed because containerd wasn't running:
```bash
root@k8s-worker:~# sudo kubeadm join 192.168.1.10:6443 --token <join-token> --discovery-token-ca-cert-hash sha256:<ca-cert-hash>
[preflight] Running pre-flight checks
error execution phase preflight: [preflight] Some fatal errors occurred:
        [ERROR CRI]: container runtime is not running: output: time="2026-05-31T16:52:59Z" level=fatal msg="validate service connection: validate CRI v1 runtime API for endpoint \"unix:///var/run/containerd/containerd.sock\": rpc error: code = Unavailable desc = connection error: desc = \"transport: Error while dialing: dial unix /var/run/containerd/containerd.sock: connect: no such file or directory\""
```

Fixed by installing containerd first (step 9 above), then retrying:
```bash
root@k8s-worker:~# sudo kubeadm join 192.168.1.10:6443 --token <join-token> --discovery-token-ca-cert-hash sha256:<ca-cert-hash>
[preflight] Running pre-flight checks
[preflight] Reading configuration from the cluster...
[preflight] FYI: You can look at this config file with 'kubectl -n kube-system get cm kubeadm-config -o yaml'
[kubelet-start] Writing kubelet configuration to file "/var/lib/kubelet/config.yaml"
[kubelet-start] Writing kubelet environment file with flags to file "/var/lib/kubelet/kubeadm-flags.env"
[kubelet-start] Starting the kubelet
[kubelet-start] Waiting for the kubelet to perform the TLS Bootstrap...

This node has joined the cluster:
* Certificate signing request was sent to apiserver and a response was received.
* The Kubelet was informed of the new secure connection details.

Run 'kubectl get nodes' on the control-plane to see this node join the cluster.
```

---

### 13. Cluster Verification (k8s-control)

```bash
root@k8s-control:~# kubectl get nodes
NAME          STATUS   ROLES           AGE     VERSION
k8s-control   Ready    control-plane   9m42s   v1.28.15
k8s-worker    Ready    <none>          39s     v1.28.15
```

```bash
root@k8s-control:~# kubectl get nodes -o wide
NAME          STATUS   ROLES           AGE     VERSION   INTERNAL-IP     EXTERNAL-IP   OS-IMAGE             KERNEL-VERSION      CONTAINER-RUNTIME
k8s-control   Ready    control-plane   10m     v1.28.15   192.168.1.10   <none>        Ubuntu 26.04 LTS      7.0.0-14-generic     containerd://2.2.2
k8s-worker    Ready    <none>          60s     v1.28.15   192.168.1.20   <none>        Ubuntu 26.04 LTS      7.0.0-14-generic     containerd://2.2.2
```

```bash
root@k8s-control:~# kubectl get pods -n kube-system
NAME                                       READY   STATUS    RESTARTS   AGE
calico-kube-controllers-6dfd5f47c4-cqg8b   1/1     Running   0          8m
calico-node-2bjl2                          1/1     Running   0          8m
calico-node-d9klx                          1/1     Running   0          2m
coredns-5ddbdfc8b6-lq2j2                  1/1     Running   0          11m
coredns-5ddbdfc8b6-vsj7t                  1/1     Running   0          11m
etcd-k8s-control                           1/1     Running   0          11m
kube-apiserver-k8s-control                 1/1     Running   0          11m
kube-controller-manager-k8s-control        1/1     Running   0          11m
kube-proxy-dn4p2                           1/1     Running   0          2m
kube-proxy-w4kmt                           1/1     Running   0          11m
kube-scheduler-k8s-control                 1/1     Running   0          11m
```

**Cluster is fully operational with 2 nodes.**

---

### 14. Deploy Workloads and Cluster Services

Commands run on k8s-control from `/root/kubernetes-infrastructure/`:

```
# Clone repo on control plane
cd /root
git clone https://github.com/example-org/kubernetes-infrastructure.git
cd kubernetes-infrastructure

# Apply namespace, RBAC, NetworkPolicy
kubectl apply -f kubernetes/namespace.yaml
# Output: namespace/production created, namespace/monitoring created,
#         serviceaccount/app-reader created, role/pod-reader created,
#         rolebinding/pod-reader-binding created,
#         networkpolicy/default-deny-ingress created

# Apply ConfigMap
kubectl apply -f kubernetes/configmap-app.yaml
# Output: configmap/app-config created

# Apply postgres with random password
POSTGRES_PASS=$(openssl rand -base64 18)
sed -i "s/change-me-before-apply/$POSTGRES_PASS/" kubernetes/postgres-statefulset.yaml
kubectl apply -f kubernetes/postgres-statefulset.yaml
# Output: secret/postgres-secret created, service/postgres-headless created,
#         statefulset.apps/postgres created

# Install metrics-server (needed for HPA)
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml

# Install Rancher local-path-provisioner (default StorageClass)
kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.28/deploy/local-path-storage.yaml
kubectl annotate storageclass local-path storageclass.kubernetes.io/is-default-class=true
```

### 15. Fix Networking Issues

```
# Pods on k8s-worker could not reach the kubernetes service IP (10.96.0.1:443)
# Cause: Calico was using IPIP mode which had routing issues on single-host VMs
# Fix: Switch Calico from IPIP to VXLAN

kubectl get ippools default-ipv4-ippool -o yaml
# ipipMode: Always, vxlanMode: Never

kubectl patch ippool default-ipv4-ippool --type=merge -p \
  '{"spec":{"ipipMode":"Never","vxlanMode":"Always","natOutgoing":true}}'

# Restart Calico and kube-proxy to pick up changes
kubectl delete pod -n kube-system -l k8s-app=calico-node
kubectl delete pod -n kube-system -l k8s-app=kube-proxy \
  --field-selector spec.nodeName=k8s-worker

# Verify connectivity from worker pod
kubectl run test-connect3 --image=busybox:1.28 --restart=Never \
  --overrides='{"apiVersion":"v1","spec":{"nodeName":"k8s-worker"}}' -- \
  sh -c "wget -qO- --timeout=10 https://10.96.0.1:443/healthz"
# Output: ok exit:0

# After fix, all pods became healthy:
kubectl get pods -n production
# postgres-0  : Running
# nginx-web-* : 2 pods Running
kubectl get pods -n kube-system -l k8s-app=metrics-server
# metrics-server : Running
kubectl get pods -n local-path-storage
# local-path-provisioner : Running
kubectl get pvc -n production
# postgres-data-postgres-0 : Bound (10Gi, local-path)
```

### 16. Deploy nginx + Ingress + TLS

```
# Deploy nginx deployment with HPA
kubectl apply -f kubernetes/deployments/nginx-deployment.yaml
# Output: deployment/nginx-web created, service/nginx-web created,
#         horizontalpodautoscaler/nginx-web-hpa created

# Create TLS cert for ingress
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /tmp/k8s-local-key.pem -out /tmp/k8s-local-cert.pem \
  -subj "/CN=k8s.local/O=k8s-local"
kubectl create secret tls k8s-local-selfsigned-tls \
  -n production --key=/tmp/k8s-local-key.pem --cert=/tmp/k8s-local-cert.pem

# Install Helm
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
# Output: helm v3.21.0 installed

# Install NGINX Ingress Controller via Helm
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo update
helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
  -n ingress-nginx --create-namespace
# Output: deployed, controller pod Running

# Apply ingress (after fixing deprecated annotation + broken TLS secret)
kubectl delete ingress production-ingress -n production
kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: production-ingress
  namespace: production
  annotations:
    nginx.ingress.kubernetes.io/ssl-redirect: "true"
    nginx.ingress.kubernetes.io/rewrite-target: /
    prometheus.io/scrape: "true"
    prometheus.io/port: "10254"
spec:
  ingressClassName: nginx
  tls:
    - hosts:
        - k8s.local
      secretName: k8s-local-selfsigned-tls
  rules:
    - host: k8s.local
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: nginx-web
                port:
                  number: 80
          - path: /health
            pathType: Prefix
            backend:
              service:
                name: nginx-web
                port:
                  number: 80
EOF

# Final verification
kubectl get pods -n production
# NAME                        READY   STATUS    RESTARTS   AGE
# nginx-web-8fddb5485-hslqv   1/1     Running   0          14m
# nginx-web-8fddb5485-t5m7l   1/1     Running   0          14m
# postgres-0                  1/1     Running   0          63m

kubectl get ingress -n production
# NAME                 CLASS   HOSTS       PORTS     AGE
# production-ingress   nginx   k8s.local   80, 443   1s

kubectl get hpa -n production
# NAME            REFERENCE              TARGETS   MINPODS   MAXPODS   REPLICAS
# nginx-web-hpa   Deployment/nginx-web   0%/70%    2         6         2

kubectl get nodes -o wide
# k8s-control   Ready   control-plane   90m+   v1.28.15   192.168.1.10
# k8s-worker    Ready   <none>          83m    v1.28.15   192.168.1.20
```

### Troubleshooting Notes
- Calico IPIP mode had routing issues on single-host multi-VM setup (packets from worker pods couldn't reach service IPs)
- Fix: switched to VXLAN mode via `kubectl patch ippool`
- NGINX Ingress Controller installed via Helm (not as a static manifest because the repo's ingress.yaml references it as a dependency)
- The ingress.yaml in the repo was updated to use `ingressClassName: nginx` instead of deprecated `kubernetes.io/ingress.class` annotation
- The TLS secret template was removed from ingress.yaml (caused apply warnings) - cert must be created separately

---

### Key Notes

- Token: `<join-token>`
- CA cert hash: `<ca-cert-hash>`
- Token expires after 24h; to generate a new one: `kubeadm token create --print-join-command`
- Ubuntu 26.04 LTS ("resolute") works with Kubernetes v1.28.15
- containerd 2.2.2 requires explicit `SystemdCgroup = true` for kubelet compatibility
- Worker did NOT have containerd pre-installed (unlike control) - needed explicit `apt install -y containerd`
- Calico v3.27.4 installed on control; automatically extends to worker on join
- All control plane pods running, both nodes Ready
- `gateway4` is deprecated in netplan on 26.04; use `routes:` instead (worked fine)

## 2026-05-31 - Final Verification

### NetworkPolicy Fix
- `default-deny-ingress` blocked ingress controller from reaching nginx
- Created `allow-ingress-to-nginx` allowing ingress-nginx namespace -> nginx-web:80
- Verified: `curl -k https://192.168.1.10:30635/ -H "Host: k8s.local"` returns nginx welcome page

### Final Cluster State
**Nodes:** 2 (control + worker), both Ready
**Workloads:** nginx (2 replicas, HPA 2-6), postgres (1 pod, 10Gi PVC)
**Ingress:** NGINX Ingress Controller -> production-ingress -> nginx-web
**Monitoring:** Prometheus, Alertmanager (2/2), Grafana, kube-state-metrics, node-exporter
**Networking:** Calico VXLAN, Tailscale on all nodes

### Known Issues
- Ingress controller runs on worker (192.168.1.20); must use NodePort :30635 or route via worker
- Control plane taint removed to share monitoring workload
- Worker has 4GB RAM / 2 vCPU; may be tight under load

---

## 2026-05-31 - Repository Update

### Full Repository Cleanup
- Fixed RAM/disk specs in all files (control 4 GB, worker 4 GB / 40 GB)
- Added missing `networkpolicy-allow-ingress.yaml` manifest
- Replaced postgres password with `change-me-before-apply` (secret leak fixed)
- Added `LICENSE` file (MIT)
- Rewrote README.md with badges, tables, detailed architecture
- Updated ARCHITECTURE.md with real specs and decision matrix
- Rewrote SETUP.md with all real commands and fixes
- Enriched TROUBLESHOOTING.md with 12 problems and solutions
- Translated all comments to English (YAML, scripts, dashboards)
- Updated docs/01-05 to reflect real cluster state
