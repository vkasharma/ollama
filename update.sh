#!/usr/bin/env bash
set -euo pipefail

# ─────────────────────────────────────────────
# Ollama Update Script
# Pulls latest image, restarts, and re-pulls models
# ─────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${SCRIPT_DIR}"

echo "▸ Updating Ollama..."

# Run backup first
if [[ -f "${SCRIPT_DIR}/backup.sh" ]]; then
    echo "  Running backup before update..."
    bash "${SCRIPT_DIR}/backup.sh"
    echo ""
fi

# Load env
set -a
source "${INSTALL_DIR}/.env"
set +a

cd "${INSTALL_DIR}"

echo "  Pulling latest images..."
docker compose pull

echo "  Restarting containers..."
docker compose up -d

echo "  Waiting for Ollama to become ready..."
for i in $(seq 1 30); do
    if curl -sf http://127.0.0.1:11434/ &>/dev/null; then
        echo "  ✓ Ollama is healthy"
        break
    fi
    if [[ $i -eq 30 ]]; then
        echo "  ⚠ Ollama did not respond within 60s — check logs:"
        echo "    docker compose logs ollama"
        exit 1
    fi
    sleep 2
done

# Pull/update models
echo ""
echo "▸ Pulling models..."
for MODEL in ${OLLAMA_MODELS}; do
    echo "  Pulling ${MODEL}..."
    docker exec ollama ollama pull "${MODEL}"
    echo "  ✓ ${MODEL} ready"
done

echo ""
echo "  Current version:"
docker exec ollama ollama --version 2>/dev/null || echo "  (could not determine version)"
echo ""
echo "  Installed models:"
docker exec ollama ollama list 2>/dev/null || echo "  (could not list models)"
echo ""
echo "✓ Update complete"
