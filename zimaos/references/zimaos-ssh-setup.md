# ZimaOS SSH Key Setup

## Problem

Setting up SSH public key authentication on ZimaOS fails with `Permission denied (publickey)` even when `authorized_keys` is correctly placed at `/DATA/.ssh/authorized_keys` with correct permissions (600 root).

## Root Cause

The default `~/.ssh/authorized_keys` path resolves to `/DATA/.ssh/authorized_keys` for the `guess` user (HOME=/DATA). However, sshd's pre-auth process (`sshd-session [priv]`) cannot access files under `/DATA/.ssh/` due to one or both of:

1. **AppArmor `docker-default` profile** — On some ZimaOS versions, the sshd listener (PID 3529) runs confined under the `docker-default` AppArmor profile, which restricts filesystem access.
2. **Privilege separation sandbox** — sshd-session's pre-auth phase runs with restricted capabilities that prevent reading from `/DATA/.ssh/` even when the process is technically running as root.

The system log confirms:
```
sshd[PID]: Could not open user 'guess' authorized keys '/DATA/.ssh/authorized_keys': Permission denied
```

## Fix

Use an alternative `AuthorizedKeysFile` path under `/etc/ssh/`, which is accessible to the pre-auth sshd process:

```bash
# 1. Create writable key directory (on ZimaOS via SSH + sudo)
sudo mkdir -p /etc/ssh/keys-root
sudo chmod 755 /etc/ssh/keys-root

# 2. Update sshd_config to use the new path
sudo sed -i 's|^#AuthorizedKeysFile.*|AuthorizedKeysFile /etc/ssh/keys-root/authorized_keys|' /etc/ssh/sshd_config
sudo sed -i 's|^AuthorizedKeysFile.*|AuthorizedKeysFile /etc/ssh/keys-root/authorized_keys|' /etc/ssh/sshd_config
grep -q "^AuthorizedKeysFile" /etc/ssh/sshd_config || \
  echo "AuthorizedKeysFile /etc/ssh/keys-root/authorized_keys" | sudo tee -a /etc/ssh/sshd_config

# 3. Validate and reload
sudo sshd -t && sudo kill -HUP $(pidof sshd | awk '{print $1}')

# 4. Add public keys
echo "ssh-ed25519 AAAAC3..." | sudo tee -a /etc/ssh/keys-root/authorized_keys
sudo chmod 600 /etc/ssh/keys-root/authorized_keys
```

## Verification

```bash
# Check AppArmor status of sshd
sudo aa-status | grep sshd

# Check sshd processes and their profiles
for pid in $(pidof sshd); do
  echo "PID $pid: $(cat /proc/$pid/attr/current 2>&1)"
done

# Test key-based login
ssh -i ~/.ssh/id_ed25519 -o BatchMode=yes guess@<host> 'whoami'
```

## References

- Community discussion: https://community.zimaspace.com/t/zimaos-creating-authorized-keys-and-adding-public-ssh-keys-in-read-only-system/4122
- GitHub workaround: https://github.com/justserdar/zimaos-coolify/discussions/1
