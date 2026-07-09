#!/usr/bin/env bash
set -euo pipefail

# Kubernetes cluster health check script
# Usage: ./health-check.sh

command -v kubectl >/dev/null 2>&1 || {
  echo "[ERROR] kubectl is required." >&2
  exit 1
}

echo "============================================"
echo "  KUBERNETES CLUSTER HEALTH CHECK"
echo "============================================"
echo

echo "[1/8] NODES"
if ! kubectl get nodes -o wide; then
  echo "[ERROR] Unable to retrieve nodes." >&2
  exit 1
fi
echo

echo "[2/8]   NODE STATUS (detailed conditions)"
kubectl describe nodes | grep -E "Conditions:|MemoryPressure|DiskPressure|PIDPressure|Ready" || true
echo

echo "[3/8]   CRITICAL PODS (kube-system, monitoring, production)"
kubectl get pods -A --field-selector status.phase!=Running 2>/dev/null | grep -v "Completed" || echo "  All pods are Running."
echo

echo "[4/8]   STORAGE (PV, PVC)"
kubectl get pv,pvc -A
echo

echo "[5/8] MONITORING"
kubectl -n monitoring get pods,svc 2>/dev/null ||   echo "  Monitoring namespace not found."
echo

echo "[6/8]   NETWORK (Services, Ingress)"
kubectl get svc -A
kubectl get ingress -A 2>/dev/null ||   echo "  No Ingress found."
echo

echo "[7/8] HPA (auto-scaling)"
kubectl get hpa -A 2>/dev/null ||   echo "  No HPA found."
echo

echo "[8/8]   RECENT EVENTS (last 30 minutes)"
kubectl get events -A --sort-by='.lastTimestamp' 2>/dev/null | tail -20
echo

echo "============================================"
echo "  HEALTH CHECK COMPLETE"
echo "============================================"
