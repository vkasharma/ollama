# CLAUDE.md — Ollama Self-Hosted Deployment

## Project Overview

Self-hosted Ollama LLM inference server deployed via Docker Compose on a Linux VM.

- **Stack**: Ollama (Docker) + nginx (host) + Load Balancer (SSL)

## Architecture

```
Internet → Load Balancer (SSL termination) → nginx :80 → 127.0.0.1:11434 → Ollama container
```

- SSL is terminated at the load balancer — nginx listens on port 80 only
- Ollama binds to `127.0.0.1:11434` (loopback only)
- No database required — Ollama stores models in `ollama-data/` volume

## Key Files

| File | Purpose |
|------|---------|
| `docker-compose.yml` | Ollama service definition |
| `deploy.sh` | First-time deployment script |
| `update.sh` | Pull latest Ollama image + restart (runs backup first) |
| `backup.sh` | Archive ollama-data to `backups/` |
| `uninstall.sh` | Stop containers + remove nginx config |

## Important Notes

- **No certbot / Let's Encrypt on the server** — SSL is handled by the load balancer
- Nginx config lives at `/etc/nginx/sites-available/ollama` (symlinked to sites-enabled)
- API key authentication is configured in nginx via Bearer token
- CPU-only setup by default (no GPU)
- Model data stored in `./ollama-data/` (can be large, multi-GB per model)
- Secrets are in `.env` (git-ignored) — never commit this file

## Common Commands

```bash
docker compose logs -f              # view logs
docker compose restart ollama       # restart ollama
docker compose down && docker compose up -d  # full restart
docker exec ollama ollama pull llama3.2      # pull a model
docker exec ollama ollama list               # list models
./backup.sh                         # manual backup
./update.sh                         # update to latest version
```
