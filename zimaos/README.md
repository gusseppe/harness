# zimaos

> Shared ZimaOS / casaOS platform knowledge used by every agent deployment in this repo.

## Contents

| Path | What |
|---|---|
| [`SKILL.md`](SKILL.md) | Platform reference: filesystem layout, Docker quirks, CasaOS UI limitations, Tailscale, SSH key setup, backup/restore, troubleshooting, pitfalls |
| [`references/zimaos-ssh-setup.md`](references/zimaos-ssh-setup.md) | Why default `~/.ssh/authorized_keys` fails and the `/etc/ssh/keys-root/` workaround |

## The 3 quirks that bite everyone

1. **`DOCKER_CONFIG=/tmp/empty`** — `/DATA/.docker/config.json` is root-owned; export this before every docker command.
2. **Bind mounts only** — CasaOS doesn't understand named volumes. Always `/DATA/AppData/<app>/dir:/container/path`.
3. **Containers are ephemeral** — all persistent data must live in bind mounts; anything written to the container's writable layer is lost on recreate/update.