# Script Robustness: ZimaOS Bash Pitfalls

Lessons from debugging the `onboard-hermes-instance` script.

## `set -euo pipefail` gotchas

### `pipefail` + `grep` without match

With `set -o pipefail`, if `grep` finds nothing (exit code 1), the entire pipeline fails and `set -e` terminates the script.

**Fix**: Always append `|| true` to grep pipes that might return empty:

```bash
HAS_CONTENT=$(ls "$DIR" 2>/dev/null | grep -v "^input\." | head -1 || true)
```

### `set -u` + unset optional variables

With `set -u` (nounset), referencing an unset variable is a fatal error.

**Fix**: Use `${VAR-}` (with dash) not `$VAR` for optional parameters:

```bash
[[ -z "${PROVIDER-}" ]] && PROVIDER="opencode-go"  # safe if PROVIDER unset
[[ -z "$PROVIDER" ]] && PROVIDER="opencode-go"     # crashes if PROVIDER unset
```

Also: `[[ -n "$INPUT_FILE" ]]` -> `[[ -n "${INPUT_FILE-}" ]]`

## `DOCKER_CONFIG` directory must exist

`export DOCKER_CONFIG=/tmp/empty` works only if `/tmp/empty` is a directory. If it doesn't exist, `docker ps` returns exit code 2 and `set -e` kills the script.

**Fix**: Add `mkdir -p "$DOCKER_CONFIG"` right after export:

```bash
export DOCKER_CONFIG=/tmp/empty
mkdir -p "$DOCKER_CONFIG"
```

## Heredoc corruption from tool redaction

When the script reaches ZimaOS, lines containing `$PASSWORD`, `$2`, `$API_KEY` etc. become literal `***` characters due to Hermes tool security redaction.

**Fix**: For scripts developed via tools, use the `--input` file mode where values are never processed through Hermes tools. For bootstrapping the first script instance, create it via CasaOS UI terminal.
