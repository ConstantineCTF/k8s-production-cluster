# 01 — VM Creation

## Objective
Create 2 Ubuntu Server 26.04 LTS VMs on the host machine with VMware Workstation 17.6.

## Specifications (final values)

| VM | vCPU | RAM (initial -> final) | Disk (initial -> final) |
|----|------|------------------------|--------------------------|
| k8s-control | 2 | 4 GB | 20 GB |
| k8s-worker | 2 | 2 GB -> 4 GB | 20 GB -> 40 GB (LVM extension) |

## Creation Steps

1. VMware Workstation -> Create New VM -> Custom
2. Hardware compatibility: Workstation 17.x
3. Installation disc: ISO Ubuntu Server 26.04 LTS
4. Guest OS: Linux -> Ubuntu 64-bit
5. VM name: `k8s-control` (or `k8s-worker`)
6. Processors: 2
7. Memory: 4096 MB (control) / 2048 MB (worker) — increase later
8. Network: Bridged (not NAT, not Host-Only)
9. I/O: LSI Logic SAS, SCSI
10. Disk: 20 GB, single file
11. Storage: VM storage directory

## Ubuntu Installation

- Language: English
- Keyboard: English (US)
- Network: DHCP (static IP after installation)
- Storage: Entire disk
- Profile:
  - Name: admin
  - Server name: k8s-control (or k8s-worker)
  - Username: kube
  - Password: <password>
- SSH: Install OpenSSH server
- Snaps: none
- Reboot

## Post-Installation Adjustments

### Worker RAM: 2 GB -> 4 GB
Modify VM settings in VMware, increase RAM, reboot.

### Worker Disk: 20 GB -> 40 GB
1. Shut down the worker VM
2. Add a new 20 GB disk in VMware (same SCSI controller)
3. Power on the VM, extend LVM:
```bash
sudo pvcreate /dev/sdb
sudo vgextend ubuntu-vg /dev/sdb
sudo lvextend -l +100%FREE /dev/ubuntu-vg/ubuntu-lv
sudo resize2fs /dev/ubuntu-vg/ubuntu-lv
```

### Control RAM: 4 GB
The control node RAM was not increased (stays at 4 GB, sufficient for the current load).

---

**← Back to [README](../README.md)** | **Next: [02 — Kubernetes Installation →](02-kubernetes-setup.md)**
