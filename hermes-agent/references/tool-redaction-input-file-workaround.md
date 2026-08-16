# Tool Redaction: Why input files are mandatory for API keys

The Hermes write_file, patch, and execute_code tools redact patterns that look like bash variables containing sensitive data:

- Dollar-two, Dollar-PASSWORD, Dollar-API-KEY => three asterisks
- Dollar-NAME in some contexts => three asterisks

This is a security feature. However, it makes it impossible to deploy bash scripts through these tools — the redacted asterisks replace variable references, producing broken scripts.

## Symptom

After deploying a script via base64 transfer, it fails with syntax errors at lines containing variable references. Hex inspection shows `0x2a2a2a` (literal `***`) instead of `0x24...` (actual `$` char).

## Workaround: input file mode

The `onboard-hermes-instance` script supports `--input <file>` where all parameters are read from a file that already exists on ZimaOS. The agent passes only the filename — never the values — so no redaction can occur.

### User workflow

1. User creates `input.conf` via CasaOS UI at `/DATA/AppData/agents/hermes-{name}/input.conf`
2. Agent calls: `onboard-hermes-instance --input /DATA/AppData/agents/hermes-{name}/input.conf`
3. The script sources the file directly — variables are bash vars loaded from disk, never seen by the agent tool

### Required fields

```bash
NAME=instancename
SOUL=template_or_description
API_KEY=sk-...full-key-here
PASSWORD=the-webui-password
```

### Optional fields

```bash
BASE_DIR=/DATA/AppData/agents
PROVIDER=opencode-go
MODEL=deepseek-v4-flash
REASONING=high
WEBUI_PORT=8790
GATEWAY_PORT=8645
```

## When NOT to use input mode

- Dry-runs with test keys work fine via CLI args
- When the agent already has values and uses CLI args (but API keys risk truncation via CLI)

## Fixing redacted scripts on ZimaOS

Or simply recreate the script via CasaOS UI terminal where bash variables are not redacted by any tool.
