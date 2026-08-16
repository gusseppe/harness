---
name: homelab-deployment
description: "ZimaOS/CasaOS platform knowledge: filesystem layout, Docker quirks, CasaOS UI limitations, Tailscale, SSH key setup, backup/restore migration, and general Docker deployment patterns. For Hermes Agent deployment specifically, see deploy-hermes-zimaos."
version: 1.0.0
author: Hermes Agent
license: MIT
platforms: [linux, macos, windows]
metadata:
  hermes:
    tags: [docker, nas, homelab, zimaos, casaos, deployment, webui, migration]
---

# Homelab Deployment

ZimaOS/CasaOS platform knowledge: how to work with Docker on ZimaOS, avoid common pitfalls, and deploy services. For **Hermes Agent deployment** specifically, see the `deploy-hermes-zimaos` skill.

## Quick Navigation

- **ZimaOS Platform** — filesystem layout, Docker quirks, CasaOS UI limitations, Tailscale, SSH key setup
- **Backup & Restore** — backing up and migrating services across ZimaOS hosts
- **Common Patterns** — bind mounts, pre-seeding, general service installation
- **Troubleshooting** — Docker, containers, permissions
- **Pitfalls** — the mistakes that bite every ZimaOS operator

---

## 1. ZimaOS Platform

### Hardware & OS
| Field | Value |
|-------|-------|
| OS | ZimaOS v1.5.x (Debian-based, CasaOS) |
| Kernel | 6.12.x |
| User | typically `guess` (uid=999, gid=1000, group `samba`) |
| Home | `/DATA` (not `/home/<user>`) |
| Storage | `/DATA` on NVMe (500GB–1TB) |
| Root FS | tiny (~1.2GB), often 100% full — **do not write to `/` or `/tmp` long-term** |
| Web UI | CasaOS at port 80 |

### Filesystem Layout
```
/DATA/
├── AppData/         # CasaOS installs all apps (Docker containers) here
│   ├── hermes/
│   ├── gitea/
│   └── ...          # one subdir per app
├── Backup/
├── Documents/
├── Downloads/
├── .docker/         # Docker root — owned by root, not writable by `guess`
└── .casaos/         # CasaOS config
```

**Key:** `/DATA/AppData/` is world-writable. Most other `/DATA` dirs are root-owned and not writable by `guess`.

### Docker Quirks

**1. `/DATA/.docker/config.json` is root-owned**
```bash
mkdir -p /tmp/empty                       # the directory must exist
export DOCKER_CONFIG=/tmp/empty           # then all docker commands work
docker compose version
```
Without `mkdir -p /tmp/empty`, docker returns exit code 2 under `set -e`. Always create the directory before exporting.

**Implementation note:** prefer `export DOCKER_CONFIG=/tmp/empty` at the top of scripts over `$DOCKER_PREFIX` variable. Using `VAR=value command` as a variable (`$PREFIX docker ...`) can fail in heredocs, function calls, and certain bash contexts. `export` is unambiguous.

**2. User must be in `docker` group**
```bash
usermod -aG docker guess
# Then start a NEW shell (change doesn't apply to current session)
```

**3. Empty bind mounts overwrite image contents**
If you mount an empty host dir to a path where the image has files, the empty dir wins and the container crashes.

**Fix: pre-seed the bind mount from the image:**
```bash
DOCKER_CONFIG=/tmp/empty docker create --name temp-extract <IMAGE>:<TAG>
DOCKER_CONFIG=/tmp/empty docker cp temp-extract:/path/in/container/. /DATA/AppData/<app>/host-dir/
DOCKER_CONFIG=/tmp/empty docker rm temp-extract
```

### CasaOS UI Limitations

**Multi-container compose:** Only the first service is imported. Use CLI for multi-container stacks.

**Named volumes:** CasaOS only understands bind mounts with explicit host paths. Use:
```yaml
volumes:
  - /DATA/AppData/<app>/data:/container/path  # ✅ bind mount
  # NOT: app-data:/container/path              # ❌ named volume fails
```

**Docker Compose:** Use `docker compose` (space, plugin), not `docker-compose` (hyphen, legacy).

### Tailscale Integration
```bash
ps aux | grep tailscaled
ls /DATA/tailscale/
nslookup <device-name>.tail<hash>.ts.net
```

### SSH Key Setup (passwordless login)

Setting up SSH public key auth on ZimaOS requires a workaround because the default `~/.ssh/authorized_keys` path (`/DATA/.ssh/`) is inaccessible to sshd's pre-auth process (AppArmor `docker-default` profile on some ZimaOS versions, or privilege separation sandboxing). Even root cannot read files under `/DATA/.ssh/` during pre-auth.

**Diagnosis**: sshd logs show `Could not open user 'guess' authorized keys '/DATA/.ssh/authorized_keys': Permission denied` even though `sudo cat /DATA/.ssh/authorized_keys` works from a shell.

**Fix: use an alternative authorized_keys path under /etc/ssh/:**

```bash
# On the ZimaOS host (via SSH with password)
sudo mkdir -p /etc/ssh/keys-root
sudo chmod 755 /etc/ssh/keys-root

# Edit sshd_config
sudo sed -i 's|^#AuthorizedKeysFile.*|AuthorizedKeysFile /etc/ssh/keys-root/authorized_keys|' /etc/ssh/sshd_config
sudo sed -i 's|^AuthorizedKeysFile.*|AuthorizedKeysFile /etc/ssh/keys-root/authorized_keys|' /etc/ssh/sshd_config
grep -q "^AuthorizedKeysFile" /etc/ssh/sshd_config || echo "AuthorizedKeysFile /etc/ssh/keys-root/authorized_keys" | sudo tee -a /etc/ssh/sshd_config

# Validate and restart
sudo sshd -t && sudo kill -HUP $(pidof sshd | awk '{print $1}')

# Add public keys
echo "ssh-ed25519 AAAAC3..." | sudo tee -a /etc/ssh/keys-root/authorized_keys
sudo chmod 600 /etc/ssh/keys-root/authorized_keys
```

**Why this works**: `/etc/ssh/keys-root/` is on the root filesystem where sshd-session (pre-auth) has read access. The default path `/DATA/.ssh/` is on a data mount where the sandboxed pre-auth process cannot traverse.

**Password caveat**: The ZimaOS user password is needed for sudo. If automating via the agent, store temporarily in a variable and send to sudo interactively. Do NOT pipe to `sudo -S` — the Hermes security guard blocks it.

---

## 2. Backup & Restore Migration

### Generic Docker Service Backup

For any Docker service on ZimaOS, back up the bind mount directories:
```bash
tar -czf /DATA/Backup/<service>-backup-$(date +%Y%m%d).tar.gz -C /DATA/AppData/<service> .
```

### Hermes-Specific Backup

For Hermes Agent data (sessions, skills, cron, memory, config):
```bash
# From inside the container
docker exec hermes-webui hermes backup -o /tmp/hermes-backup.zip
docker cp hermes-webui:/tmp/hermes-backup.zip .

# If hermes CLI is not in the container
docker exec hermes-webui pip install hermes-agent
docker exec hermes-webui hermes backup -o /tmp/hermes-backup.zip
docker cp hermes-webui:/tmp/hermes-backup.zip .
```

### File Transfer to ZimaOS

**SCP with password auth fails** by default. Use SSH keys (set up once, then `scp` works) or Paramiko SFTP from scripts.

### Post-Migration: Fix Stale Paths

After importing a backup from another machine, paths like workspace directories and `WIKI_PATH` still point to the source machine. Fix:
- Rewrite `/path/to/life` → `/workspace` in `workspaces.json` and `last_workspace.txt`
- Update `WIKI_PATH` in `.env` to point to the ZimaOS workspace path

## Troubleshooting

### Container won't start / permission errors
- Check `WANTED_UID` matches the host user (`id -u` — ZimaOS is typically 999)
- Add `HERMES_SKIP_CHMOD=1` to environment
- Verify bind mount dirs exist on host and are writable by the container user

### Docker says "permission denied" on socket
1. Is user in `docker` group? `id <user>`
2. If not: `sudo usermod -aG docker <user>` then re-login
3. If yes: use `DOCKER_CONFIG=/tmp/empty` prefix

### Container keeps restarting, logs say "file not found"
1. Find the missing file in logs
2. Check if it's in a bind mount that's empty on host
3. If yes, pre-seed using `docker create` + `docker cp` pattern

### Container image won't update (stale cached layers)
```bash
DOCKER_CONFIG=/tmp/empty docker compose pull --no-cache
DOCKER_CONFIG=/tmp/empty docker compose up -d --force-recreate
```

---

## Common Patterns

### "Install service X on ZimaOS"
1. SSH into the host
2. Use `DOCKER_CONFIG=/tmp/empty` prefix for all Docker commands
3. Decide:
   - **It's another Hermes instance** → use `onboard-hermes-instance` (see `deploy-hermes-zimaos`, multi-instance section)
   - **CasaOS App Store has it** → install via UI (simplest)
   - **Official Docker image** → write compose to `/DATA/AppData/<app>/`, pre-seed bind mounts if needed, `docker compose up -d`
   - **Custom installer** → install to `/DATA/AppData/<app>/`, NOT `/opt/` or `/var/` (root partition is tiny)

### "Docker compose says 'field Source must not be empty'"
You're using a named volume. ZimaOS CasaOS only understands bind mounts. Replace `volume-name:/path` with `/DATA/AppData/<app>/dir:/path`.

### "Container writes to disk but data disappears on restart"
The data path is inside the container's ephemeral filesystem, not a bind mount. Add a volume entry mapping a host directory.

---

## Pitfalls

1. **Forgetting `DOCKER_CONFIG=/tmp/empty`** — `docker compose` silently fails or throws permission errors.
2. **Writing to `/var` or `/opt`** — root partition is ~1.2GB and often full. Always use `/DATA/AppData/`.
3. **Using `docker-compose` (hyphen)** — not installed on ZimaOS. Use `docker compose` (space, plugin).
4. **Mounting empty host dir over image code** — silently breaks the container. Pre-seed the host dir first.
5. **Expecting CasaOS UI to manage multi-container stacks** — only the first service shows. Use `docker compose` CLI.
6. **Trying to chown `/DATA/.docker/config.json`** — ZimaOS regenerates it on reboot. Use `DOCKER_CONFIG=/tmp/empty`.
7. **Adding user to `docker` group, expecting immediate effect** — group change requires a new shell or re-login.
8. **SSH public key auth fails with "Permission denied"** — the default `~/.ssh/authorized_keys` path is inaccessible to sshd pre-auth. Use the workaround under **SSH Key Setup** above.
9. **Post-migration stale paths** — after importing data from another machine, fix workspace paths in `workspaces.json` and `WIKI_PATH` in `.env`.
