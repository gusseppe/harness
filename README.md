# Harness

> Different agent deployments for homelab. Each folder contains the **complete process** to deploy a new agent on ZimaOS.

## Repo layout

| Folder | Contents |
|---|---|
| [`zimaos/`](zimaos/) | Shared ZimaOS platform knowledge: filesystem layout, Docker quirks, SSH key setup, backup/restore |
| [`hermes-agent/`](hermes-agent/) | Full deploy playbook for **Hermes Agent** (WebUI + gateway): skill, onboard/offboard scripts, templates, pitfalls |
| *(future)* | One folder per new agent (e.g. `dsh/` for DeepSeek Harness) |

## How it works

1. **Each agent folder is self-contained** — SKILL.md (the runbook), `scripts/` (onboard/offboard/extract), `templates/` (input.conf, compose, souls), `references/` (pitfalls solved in production).
2. **Secrets are never in this repo** — API keys and passwords are captured **at onboarding time** via `input.conf` (which lives on the ZimaOS host only, gitignored here). Only the *template* is committed.
3. **Deploy flow** (per agent): user provides NAME / SOUL / API_KEY / PASSWORD → create `input.conf` → **dry-run** → confirm → deploy → verify endpoints.

## ZimaOS quick facts

- Host: ZimaOS v1.5.x (Debian-based), user `guess`, apps under `/DATA/AppData/<app>/`
- Docker quirk: `export DOCKER_CONFIG=/tmp/empty` before any docker command
- CasaOS UI only understands **bind mounts**, not named volumes
- All persistent data must live in bind mounts — containers are ephemeral by design

See [`zimaos/SKILL.md`](zimaos/SKILL.md) for the full platform reference.

## Contributing a new agent

1. Copy the structure from `hermes-agent/`
2. Document the real process you used (scripts + pitfalls)
3. Keep the repo **public-safe**: no API keys, no passwords, no real hostnames