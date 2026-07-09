#!/usr/bin/env bash
set -euo pipefail

# Automatically detects the repo root to avoid non-portable absolute paths.
# Moves to the script's parent directory then resolves its absolute path.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NAMESPACE_FILE="${ROOT_DIR}/kubernetes/namespace.yaml"
MONITORING_RULES_FILE="${ROOT_DIR}/monitoring/prometheus-rules.yaml"
WORKLOAD_FILE="${ROOT_DIR}/kubernetes/deployments/nginx-deployment.yaml"

command -v kubectl >/dev/null 2>&1 || { echo "kubectl is required."; exit 1; }

echo "[1/5] Applying namespace and base policies"
kubectl apply -f "${NAMESPACE_FILE}"

echo "[2/5] Deploying base workloads"
kubectl apply -f "${WORKLOAD_FILE}"

echo "[3/5] Deploying monitoring rules"
kubectl apply -f "${MONITORING_RULES_FILE}" || echo "PrometheusRule skipped (CRD may not exist)."

echo "[4/5] Final checks"
kubectl get nodes
kubectl get pods -n production
kubectl get svc -n production

echo "[5/5] Cluster initialized successfully"
