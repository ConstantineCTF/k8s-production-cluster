#!/usr/bin/env bash
set -euo pipefail

# etcd backup script with TLS authentication
# Usage: ./backup-etcd.sh
# Requires etcdctl and control plane certificates

BACKUP_DIR="/var/backups/etcd"
RETENTION_DAYS=7
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
SNAPSHOT_FILE="${BACKUP_DIR}/etcd-snapshot-${TIMESTAMP}.db"
ARCHIVE_FILE="${SNAPSHOT_FILE}.tar.gz"

# Check etcdctl availability
command -v etcdctl >/dev/null 2>&1 || {
  echo "[ERROR] etcdctl is required. Install etcd-client." >&2
  exit 1
}

mkdir -p "${BACKUP_DIR}"

echo "[$(date +%Y-%m-%dT%H:%M:%S%z)] Starting etcd backup"

# Control plane certificate paths
ETCD_CERT_DIR="/etc/kubernetes/pki/etcd"
ETCDCTL_API=3 etcdctl snapshot save "${SNAPSHOT_FILE}" \
  --endpoints=https://127.0.0.1:2379 \
  --cacert="${ETCD_CERT_DIR}/ca.crt" \
  --cert="${ETCD_CERT_DIR}/server.crt" \
  --key="${ETCD_CERT_DIR}/server.key"

tar -czf "${ARCHIVE_FILE}" -C "${BACKUP_DIR}" "$(basename "${SNAPSHOT_FILE}")"
rm -f "${SNAPSHOT_FILE}"

echo "[$(date +%Y-%m-%dT%H:%M:%S%z)] Backup created: ${ARCHIVE_FILE}"

# Rotation: delete backups older than RETENTION_DAYS days
find "${BACKUP_DIR}" -type f -name 'etcd-snapshot-*.tar.gz' -mtime +"${RETENTION_DAYS}" -print -delete

echo "[$(date +%Y-%m-%dT%H:%M:%S%z)] Rotation complete (>${RETENTION_DAYS} days)"
