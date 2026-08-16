# Password Auth Pitfall

The most common post-deploy failure: WebUI says "invalid password" despite the `.env` having the correct value.

## Root causes (in order of likelihood)

### 1. `.env` has bare API key on line 1

The `.env` file must contain valid bash `KEY=value` lines. If the first line is a bare API key value without a variable name (e.g. `sk-ynp...` instead of `OPENCODE_GO_API_KEY=sk-ynp...`), `source .env` breaks at line 1 and `HERMES_WEBUI_PASSWORD` is never read.

**Fix**: Always write `PROVIDER_KEY=$API_KEY_VALUE`, never bare values. The `onboard-hermes-instance` script maps provider names to env var keys automatically.

### 2. Password in compose AND `.env` (dual-source-of-truth)

The password must be ONLY in the `.env` file, NOT in the docker-compose environment. Having it in both creates a race condition where the WebUI reads one source and the `.pbkdf2_key` is generated from the other.

**Fix**: Remove `HERMES_WEBUI_PASSWORD` from compose environment. The `.env` file alone is the source of truth.

### 3. `.pbkdf2_key` stale after password change

The WebUI generates `.pbkdf2_key` and `.signing_key` on first startup from the password value. If the password is changed in `.env` but these keys are not deleted, login fails because the hash still matches the old password.

**Fix**: After changing the password in `.env`, always delete:
```bash
rm -f /path/to/hermes-{name}/home/webui/.pbkdf2_key
rm -f /path/to/hermes-{name}/home/webui/.signing_key
rm -f /path/to/hermes-{name}/home/webui/.login_attempts.json
```
Then restart the container. The WebUI will regenerate them from the new password.

### 4. WebUI reads password from `/tmp/hermeswebui_root_env.txt`

The WebUI init script generates `/tmp/hermeswebui_root_env.txt` from the `.env` file at container startup. If the password is changed in `.env` but the container is NOT restarted, the WebUI still uses the old cached value.

**Fix**: Always `docker compose restart` after changing `.env`.

## Diagnostic commands

```bash
# Check .env content (hex)
xxd /DATA/AppData/agents/hermes-{name}/home/.env | grep -A1 PASSWORD

# Check container env
docker exec hermes-webui-{name} env | grep PASSWORD

# Check generated root env
docker exec hermes-webui-{name} cat /tmp/hermeswebui_root_env.txt | grep PASSWORD

# Check pbkdf2 exists
ls -la /DATA/AppData/agents/hermes-{name}/home/webui/.pbkdf2_key
```

Expected: the password value should be identical in all three sources.
