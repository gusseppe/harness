# hermes-agent

> Complete deploy playbook for **Hermes Agent** (WebUI + gateway) on ZimaOS, single-container per instance.

This folder is the reference implementation for onboarding a new agent. Use it as the template for other agents (e.g. DeepSeek Harness) that will live in their own folders.

## Contents

| Path | What |
|---|---|
| [`SKILL.md`](SKILL.md) | The runbook — architecture, input.conf format, workflow, update procedure, pitfalls |
| [`scripts/onboard-hermes-instance`](scripts/onboard-hermes-instance) | Creates a new instance from `input.conf` (dry-run support, port auto-assign) |
| [`scripts/offboard-hermes-instance`](scripts/offboard-hermes-instance) | Removes an instance (container + dir) |
| [`scripts/extract-hermes-agent-source.sh`](scripts/extract-hermes-agent-source.sh) | Pre-seeds the agent source bind mount from the image (`/opt/hermes`) |
| [`scripts/sync-wiki-to-zimaos.sh`](scripts/sync-wiki-to-zimaos.sh) | rsyncs a local Obsidian vault to the ZimaOS workspace |
| [`templates/input.conf`](templates/input.conf) | Onboarding parameters template (NAME/SOUL/API_KEY/PASSWORD) |
| [`templates/docker-compose.yml`](templates/docker-compose.yml) | Reference compose: agent + webui services |
| [`templates/souls/`](templates/souls/) | Example SOUL prompts |
| [`references/`](references/) | Pitfalls solved in production (password auth, script robustness, tool redaction, WebUI confusion) |

## Layout on ZimaOS

```
/DATA/AppData/hermes/          personal agent (data, sessions, wiki)
/DATA/AppData/agents/hermes-{name}/   one dir per instance: input.conf + compose
/DATA/AppData/agents/scripts/         the onboard/offboard scripts
/DATA/AppData/hermes/src/             agent source (shared, read-only mount)
```

## Onboard flow

```bash
# 1. Create input.conf (see templates/input.conf)
mkdir -p /DATA/AppData/agents/hermes-<name>
# ... fill NAME, SOUL, API_KEY, PASSWORD ...

# 2. Dry-run
/DATA/AppData/agents/scripts/onboard-hermes-instance \
  --input /DATA/AppData/agents/hermes-<name>/input.conf --dry-run

# 3. Deploy (after confirming the preview)
/DATA/AppData/agents/scripts/onboard-hermes-instance \
  --input /DATA/AppData/agents/hermes-<name>/input.conf

# 4. Verify
curl -s -o /dev/null -w '%{http_code}' http://localhost:<port>/api/skills   # 401
curl -s -o /dev/null -w '%{http_code}' http://localhost:<port>/             # 302
```

**Secrets policy:** API keys and passwords are captured at onboarding time in `input.conf` on the ZimaOS host. They are never committed to this repo — `templates/input.conf` holds placeholders only.