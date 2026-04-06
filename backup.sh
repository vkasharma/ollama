#!/usr/bin/env bash
set -euo pipefail

# ─────────────────────────────────────────────
# Ollama Backup Script
# Backs up model data and configuration
# Run manually or via cron
# ─────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${SCRIPT_DIR}"
BACKUP_DIR="${INSTALL_DIR}/backups"
RETENTION_DAYS=30
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

mkdir -p "${BACKUP_DIR}"

echo "▸ Backing up Ollama (${TIMESTAMP})..."

# ── Ollama data directory (models, configs) ──
echo "  Archiving Ollama data..."
tar -czf "${BACKUP_DIR}/ollama-data_${TIMESTAMP}.tar.gz" \
    -C "${INSTALL_DIR}" ollama-data/

echo "  ✓ Ollama data backed up"

# ── Prune old backups ──
echo "  Pruning backups older than ${RETENTION_DAYS} days..."
find "${BACKUP_DIR}" -type f -mtime +${RETENTION_DAYS} -delete

echo ""
echo "✓ Backup complete → ${BACKUP_DIR}/"
ls -lh "${BACKUP_DIR}/"*"${TIMESTAMP}"* 2>/dev/null || true
