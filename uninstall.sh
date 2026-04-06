#!/usr/bin/env bash
set -euo pipefail

# ─────────────────────────────────────────────
# Ollama Uninstall Script
# ─────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${SCRIPT_DIR}"

echo "⚠  This will stop Ollama and remove its nginx config."
echo "   Data in ${INSTALL_DIR} will NOT be deleted automatically."
echo ""
read -rp "Are you sure? (yes/no): " CONFIRM
[[ "$CONFIRM" != "yes" ]] && echo "Aborted." && exit 0

echo "▸ Stopping containers..."
cd "${INSTALL_DIR}" && docker compose down

echo "▸ Removing nginx config..."
rm -f /etc/nginx/sites-enabled/ollama
rm -f /etc/nginx/sites-available/ollama
nginx -t && systemctl reload nginx
echo "  ✓ Nginx config removed"

echo ""
echo "✓ Ollama has been stopped and nginx config removed."
echo ""
echo "  Data is still at: ${INSTALL_DIR}"
echo "  To fully remove:  rm -rf ${INSTALL_DIR}"
echo "  To remove images: docker image prune -a"
