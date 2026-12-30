#!/bin/bash
# Exercises ServiceSupervisor against a fake repo, a fake `pnpm` and spare ports (18787 to
# 18790),
# under a scratch HOME. It proves adoption, restart, give-up and that stopOwned reaps the
# grandchildren of a process group. Nothing real is started, stopped or written: the real
# config, logs, login items and the default ports are not touched (phase F only probes them).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
notch="$(cd "$here/.." && pwd)"
export PATH="/opt/homebrew/bin:/Users/$(id -un)/Library/pnpm/bin:$PATH"
command -v node >/dev/null || { echo "node not found on PATH" >&2; exit 1; }

work="$(mktemp -d "${TMPDIR:-/tmp}/notch-selftest.XXXXXX")"
trap 'pkill -f "$work/fake-svc.js" || true; rm -rf "$work"' EXIT

mkdir -p "$work/home" "$work/repo/stacks/claude/proxy" "$work/bin"
: > "$work/repo/stacks/claude/proxy/proxy.ts"

cat > "$work/fake-svc.js" <<'JS'
require('node:http').createServer((_req, res) => res.end('ok')).listen(Number(process.argv[2]), '127.0.0.1');
JS

cat > "$work/bin/pnpm" <<'SH'
#!/bin/sh
case "$*" in
  *claude-server*) port=$CLAUDE_SERVER_PORT ;;
  *claude-proxy*) port=$CLAUDE_PROXY_PORT ;;
  *codex-server*) port=$CODEX_SERVER_PORT ;;
  *codex-proxy*) port=$CODEX_PROXY_PORT ;;
  *) port=$ADMIN_PORT ;;
esac
if [ -f "$FAKE_DIR/fail" ]; then echo "boom: simulated crash"; exit 1; fi
node "$FAKE_DIR/fake-svc.js" "$port" &
wait
SH
chmod +x "$work/bin/pnpm"

swiftc -swift-version 5 -o "$work/selftest" "$notch"/Sources/ClaudeNotch/Services/*.swift "$here/selftest/main.swift"
HOME="$work/home" CLAUDE_NOTCH_HOME="$work/home" FAKE_DIR="$work" "$work/selftest"
