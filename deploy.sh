#!/usr/bin/env bash
set -euo pipefail

# ─────────────────────────────────────────────────────────────
# Ollama Deployment Script
# Deploys Ollama via Docker Compose
# with nginx reverse proxy (SSL terminated upstream)
# ─────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${SCRIPT_DIR}"

echo "══════════════════════════════════════════════"
echo "  Ollama Self-Hosted Deployment"
echo "══════════════════════════════════════════════"
echo ""

# ── Collect configuration ──────────────────────────────────
read -rp "Enter your domain for Ollama (e.g. ollama.example.com): " DOMAIN
if [[ -z "$DOMAIN" ]]; then
    echo "Error: Domain is required." && exit 1
fi

echo ""
echo "Domain:  ${DOMAIN}"
echo ""
read -rp "Continue? (y/n): " CONFIRM
[[ "$CONFIRM" != "y" ]] && echo "Aborted." && exit 1

# ── Pre-flight checks ─────────────────────────────────────
echo ""
echo "▸ Running pre-flight checks..."

# Docker
if ! command -v docker &>/dev/null; then
    echo "  ✗ Docker not found. Installing..."
    curl -fsSL https://get.docker.com | sh
    systemctl enable --now docker
    echo "  ✓ Docker installed"
else
    echo "  ✓ Docker found"
fi

# Docker Compose (v2 plugin)
if ! docker compose version &>/dev/null; then
    echo "  ✗ Docker Compose plugin not found. Installing..."
    apt-get update -qq && apt-get install -y -qq docker-compose-plugin
    echo "  ✓ Docker Compose installed"
else
    echo "  ✓ Docker Compose found"
fi

# Nginx
if ! command -v nginx &>/dev/null; then
    echo "  ✗ Nginx not found — this script expects nginx already installed."
    exit 1
else
    echo "  ✓ Nginx found"
fi

# ── Create data directory ─────────────────────────────────
echo ""
echo "▸ Setting up ${INSTALL_DIR}..."
mkdir -p "${INSTALL_DIR}/ollama-data"

# ── Generate API key ──────────────────────────────────────
API_KEY=$(openssl rand -hex 32)

# ── Write .env if it doesn't exist ─────────────────────────
if [[ ! -f "${INSTALL_DIR}/.env" ]]; then
    cat > "${INSTALL_DIR}/.env" <<EOF
# Ollama Environment Configuration
# Generated on $(date -Iseconds)

# ── Domain ──
DOMAIN_NAME=${DOMAIN}

# ── Models to pull on deploy/update ──
# Space-separated list of models
OLLAMA_MODELS="llama3.2:3b mistral:7b"

# ── API Key (used by nginx for Bearer token auth) ──
OLLAMA_API_KEY=${API_KEY}
EOF
    chmod 600 "${INSTALL_DIR}/.env"
    echo "  ✓ .env created (API key auto-generated)"
else
    echo "  ✓ .env already exists (keeping existing)"
fi

# Load env
set -a
source "${INSTALL_DIR}/.env"
set +a

# ── Write docker-compose.yml ──────────────────────────────
cat > "${INSTALL_DIR}/docker-compose.yml" <<'COMPOSE'
services:
  ollama:
    image: ollama/ollama:latest
    container_name: ollama
    restart: unless-stopped
    ports:
      - "127.0.0.1:11434:11434"
    volumes:
      - ./ollama-data:/root/.ollama
    environment:
      - OLLAMA_HOST=0.0.0.0:11434
COMPOSE

echo "  ✓ docker-compose.yml created"

# ── Write nginx config ─────────────────────────────────────
NGINX_CONF="/etc/nginx/sites-available/ollama"

cat > "${NGINX_CONF}" <<NGINX
# ─────────────────────────────────────────────
# Ollama reverse proxy — managed by deploy.sh
# SSL terminated upstream (LB / Cloudflare)
# ─────────────────────────────────────────────

server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN_NAME};

    # Security headers
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;

    # Large model uploads (pulling models can be multi-GB)
    client_max_body_size 4G;

    location / {
        # Require Bearer token
        if (\$http_authorization != "Bearer ${OLLAMA_API_KEY}") {
            return 401 '{"error": "Unauthorized. Provide header: Authorization: Bearer <API_KEY>"}';
        }

        proxy_pass http://127.0.0.1:11434;

        proxy_set_header Host              \$host;
        proxy_set_header X-Real-IP         \$remote_addr;
        proxy_set_header X-Forwarded-For   \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;

        # Don't pass the auth header to Ollama
        proxy_set_header Authorization     "";

        # Streaming support for model responses
        proxy_http_version 1.1;
        proxy_buffering off;
        proxy_cache off;

        # Long timeouts for model inference
        proxy_read_timeout  600s;
        proxy_send_timeout  600s;
        proxy_connect_timeout 60s;
    }
}
NGINX

echo "  ✓ Nginx config written to ${NGINX_CONF}"

# Enable the site
ln -sf "${NGINX_CONF}" /etc/nginx/sites-enabled/ollama
echo "  ✓ Nginx site enabled"

# Test and reload nginx
nginx -t && systemctl reload nginx
echo "  ✓ Nginx reloaded"

# ── Start Ollama ──────────────────────────────────────────
echo ""
echo "▸ Starting Ollama..."
cd "${INSTALL_DIR}"
docker compose pull
docker compose up -d

# Wait for healthy
echo "  Waiting for Ollama to become ready..."
for i in $(seq 1 30); do
    if curl -sf http://127.0.0.1:11434/ &>/dev/null; then
        echo "  ✓ Ollama is running!"
        break
    fi
    if [[ $i -eq 30 ]]; then
        echo "  ⚠ Ollama did not respond within 60s — check logs:"
        echo "    docker compose logs ollama"
        exit 1
    fi
    sleep 2
done

# ── Pull models ───────────────────────────────────────────
echo ""
echo "▸ Pulling models..."
for MODEL in ${OLLAMA_MODELS}; do
    echo "  Pulling ${MODEL}..."
    docker exec ollama ollama pull "${MODEL}"
    echo "  ✓ ${MODEL} ready"
done

# ── Print summary ──────────────────────────────────────────
echo ""
echo "══════════════════════════════════════════════"
echo "  Deployment Complete!"
echo "══════════════════════════════════════════════"
echo ""
echo "  URL:       https://${DOMAIN_NAME}"
echo "  API Key:   ${OLLAMA_API_KEY}"
echo "  Install:   ${INSTALL_DIR}"
echo "  Env:       ${INSTALL_DIR}/.env"
echo ""
echo "  ── Installed Models ──"
docker exec ollama ollama list 2>/dev/null || echo "  (could not list models)"
echo ""
echo "  ── Test the API ──"
echo "  curl -H 'Authorization: Bearer ${OLLAMA_API_KEY}' https://${DOMAIN_NAME}/api/tags"
echo ""
echo "══════════════════════════════════════════════"
