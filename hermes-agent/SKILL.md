---
name: deploy-hermes-zimaos
description: "Deploy Hermes Agent on ZimaOS. Single-container via input.conf per instance under /DATA/AppData/agents/. Includes onboard/offboard scripts. For ZimaOS platform knowledge see homelab-deployment."
---

# Deploy Hermes Agent on ZimaOS

Single-container deployment. Each instance lives at `/DATA/AppData/agents/hermes-{name}/` with its own config, SOUL, workspace, and ports.

## Quick Start

```
# 1. Create input.conf in a new directory
mkdir -p /DATA/AppData/agents/hermes-<name>
cat > /DATA/AppData/agents/hermes-<name>/input.conf << EOF
NAME=<name>
SOUL=<description or template>
PROVIDER=opencode-go
API_KEY=***
PASSWORD=***
BASE_DIR=/DATA/AppData/agents
MODEL=deepseek-v4-pro
EOF

# 2. Dry-run
/DATA/AppData/agents/scripts/onboard-hermes-instance --input /DATA/AppData/agents/hermes-<name>/input.conf --dry-run

# 3. Deploy
/DATA/AppData/agents/scripts/onboard-hermes-instance --input /DATA/AppData/agents/hermes-<name>/input.conf

# 4. Remove
/DATA/AppData/agents/scripts/offboard-hermes-instance --name <name>
```

## Architecture

| Path | Purpose |
|---|---|
| `/DATA/AppData/hermes/` | **Your personal agent** — has its own data, sessions, wiki |
| `/DATA/AppData/agents/hermes-{name}/` | **New agent instances** — one per person |
| `/DATA/AppData/agents/scripts/` | Deployment scripts (onboard, offboard) |
| `/DATA/AppData/hermes/templates/souls/` | SOUL templates shared across instances |
| `/DATA/AppData/hermes/src/` | Hermes agent source code (shared, read-only mount) |

## input.conf Format

```
NAME=alice
SOUL="Asistente que ayuda con..."
PROVIDER=opencode-go
API_KEY=***
PASSWORD=***
BASE_DIR=/DATA/AppData/agents
MODEL=deepseek-v4-flash
WEBUI_PORT=8791
REASONING=high
```

| Field | Required | Default |
|---|---|---|
| NAME | ✅ | — |
| SOUL | ✅ | — |
| API_KEY | ✅ | — |
| PASSWORD | ✅ | — |
| PROVIDER | — | `opencode-go` |
| MODEL | — | `deepseek-v4-pro` |
| BASE_DIR | — | `/DATA/AppData/agents` |
| WEBUI_PORT | — | auto from 8788 |
| GATEWAY_PORT | — | auto from 8643 |
| REASONING | — | (not set) |

## Bundled Resources

| Resource | Location |
|---|---|
| `scripts/onboard-hermes-instance` | `/DATA/AppData/agents/scripts/` |
| `scripts/offboard-hermes-instance` | `/DATA/AppData/agents/scripts/` |
| SOUL templates | `/DATA/AppData/hermes/templates/souls/` |

## Workflow — Always follow this

1. **User provides**: NAME, SOUL, API_KEY, PASSWORD (4 required)
2. **Create input.conf** in `/DATA/AppData/agents/hermes-{name}/` with those values
3. **Dry-run first**: `onboard-hermes-instance --input <file> --dry-run`
4. **Confirm with user** that container name, ports, model look correct
5. **Deploy**: same command without `--dry-run`
6. **Verify**: `curl -s http://localhost:<port>/api/skills` returns 200

## Update (WebUI + agent code)

**Why host-side, not in-WebUI:** the container is ephemeral by design — all data lives in bind mounts (`home/` → `.hermes`, `life/` → workspace). In-container updates write to the writable layer and are lost/inconsistent on next recreate; the agent code mount is `ro` so it can't be updated from inside anyway. Host-side image pull + recreate is the canonical path.

```bash
# 1. Pull both images
docker pull ghcr.io/nesquena/hermes-webui:latest
docker pull nousresearch/hermes-agent:latest

# 2. Backup current src
tar -czf /DATA/Backup/hermes-src-$(date +%Y%m%d-%H%M%S).tar.gz -C /DATA/AppData/hermes src

# 3. Extract NEW source to src.new (never overwrite live src in place)
mkdir -p /DATA/AppData/hermes/src.new
TEMP=hermes-extract-$$
docker create --name $TEMP nousresearch/hermes-agent:latest
docker cp $TEMP:/opt/hermes/. /DATA/AppData/hermes/src.new/
docker rm $TEMP

# 4. Swap + recreate
cd /DATA/AppData/hermes
docker compose stop
mv src src.old-$(date +%Y%m%d-%H%M%S)
mv src.new src
docker compose up -d --force-recreate

# 5. Verify + cleanup
docker inspect hermes-webui --format '{{.State.Health.Status}}'   # healthy
curl -s -o /dev/null -w '%{http_code}' http://localhost:8787/        # 302
docker image prune -f
```

Verified 2026-08-15: webui image 29-jun → 15-ago digest, agent code re-extracted, container healthy, sessions/config intact. Freed 5.3GB via prune. Keep the tar.gz backup + `src.old-*` dir until verified.

## Post-deploy

```bash
# Check status
docker ps --filter name=hermes-webui-<name>

# Check skills
curl -s -o /dev/null -w '%{http_code}' http://localhost:<port>/api/skills  # should be 401

# Check login 
curl -s -o /dev/null -w '%{http_code}' http://localhost:<port>/  # should be 302
```

## Pitfalls

1. **Password invalid after deploy** — The `.env` file `HERMES_WEBUI_PASSWORD=*** ` must source correctly. If the password was changed, delete `home/webui/.pbkdf2_key` and restart.

2. **API key "truncated"** — Never abbreviate API keys in code. Use the exact value the user provides. The `input.conf` approach prevents this because the key goes directly into the file.

3. **`/api/skills` returns 500** — Missing `src/` bind mount or empty `src/`. Ensure `docker compose` has `src:/home/hermeswebui/.hermes/hermes-agent:ro`.

4. **`docker compose` fails** — Missing `DOCKER_CONFIG=/tmp/empty`. Script handles this but manual commands need it.

5. **Instance dir already exists** — If the directory was partially created, clean it first or the script will refuse to overwrite. Use `offboard-hermes-instance` or `rm -rf`.

6. **Port conflict** — Auto-assignment scans occupied ports. If you specify a port that's in use, the script exits with an error.

7. **`${VAR}` redaction in tool-generated scripts** — `$` variable patterns may be corrupted when scripts pass through AI tools. Always verify script syntax with `bash -n` before use. If variables are missing `$` signs, redeploy the script using direct terminal copy-paste.
