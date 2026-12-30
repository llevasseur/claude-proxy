#!/bin/bash
# Builds Claude Notch, installs it to ~/Applications, writes its config and launches it.
# Launch at login is enabled by the app itself on first run (the gear menu toggles it).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
notch="$(cd "$here/.." && pwd)"
config_dir="$HOME/Library/Application Support/ClaudeNotch"

# One install at a time, by hand or from the pull hook. A second one waits for the first.
if [ -z "${NOTCH_INSTALL_LOCKED:-}" ]; then
  mkdir -p "$config_dir"
  NOTCH_INSTALL_LOCKED=1 exec /usr/bin/lockf -k "$config_dir/install.lock" /bin/bash "$here/install.sh"
fi
unset NOTCH_INSTALL_LOCKED

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

node_bin="$(command -v node || true)"
pnpm_bin="$(command -v pnpm || true)"
[ -n "$node_bin" ] || { echo "install: node not found on PATH. Install Node 22.18 or newer first." >&2; exit 1; }
[ -n "$pnpm_bin" ] || { echo "install: pnpm not found on PATH. Install pnpm first." >&2; exit 1; }
node_version="$("$node_bin" -p 'process.versions.node')"
"$node_bin" -e '
  const [major, minor] = process.versions.node.split(".").map(Number);
  process.exit(major > 22 || (major === 22 && minor >= 18) ? 0 : 1);
' || { echo "install: node $node_version is older than 22.18" >&2; exit 1; }

common_dir="$(git -C "$notch" rev-parse --path-format=absolute --git-common-dir)"
repo_root="$(dirname "$common_dir")"

bash "$here/build-app.sh"

app_name="Claude Notch.app"
built="$notch/.build/$app_name"
dest_dir="$HOME/Applications"
dest="$dest_dir/$app_name"

# Quit a running copy first. The app stops the services it started when it terminates.
if pgrep -x ClaudeNotch > /dev/null; then
  osascript -e 'tell application id "dev.claude-proxy.notch" to quit' || true
  for _ in $(seq 1 20); do
    pgrep -x ClaudeNotch > /dev/null || break
    sleep 0.5
  done
  if pgrep -x ClaudeNotch > /dev/null; then
    echo "install: Claude Notch is still running; quit it and run this again" >&2
    exit 1
  fi
fi

mkdir -p "$dest_dir"
rm -rf "$dest"
ditto "$built" "$dest"
codesign --verify --strict "$dest"

# PATH for the services: node's and pnpm's directories first, then the invoking shell's PATH,
# then the system directories. The app launched at login only has the bare launchd PATH.
path_value="$(dirname "$node_bin"):$(dirname "$pnpm_bin"):$PATH:/usr/bin:/bin:/usr/sbin:/sbin"
"$node_bin" -e '
  const fs = require("node:fs");
  const [file, repoRoot, rawPath] = process.argv.slice(1);
  let config = {};
  try { config = JSON.parse(fs.readFileSync(file, "utf8")); } catch (error) {
    if (error.code !== "ENOENT") throw error;
  }
  const seen = new Set();
  const path = rawPath.split(":").filter((entry) => entry && !seen.has(entry) && seen.add(entry)).join(":");
  // A stack whose .env moves a port off its default needs the same number here, since the
  // app probes the port it is told and this script never reads .env. Unset keeps what the
  // config already holds.
  const ports = {};
  for (const [key, name] of [["proxyPort", "NOTCH_PROXY_PORT"], ["serverPort", "NOTCH_SERVER_PORT"], ["adminPort", "NOTCH_ADMIN_PORT"], ["codexProxyPort", "NOTCH_CODEX_PROXY_PORT"], ["codexServerPort", "NOTCH_CODEX_SERVER_PORT"]]) {
    const raw = process.env[name];
    if (raw === undefined || raw === "") continue;
    const port = Number(raw);
    if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error(`${name} is not a port: ${raw}`);
    ports[key] = port;
  }
  fs.writeFileSync(file, JSON.stringify({ ...config, ...ports, repoRoot, path }, null, 2) + "\n");
' "$config_dir/config.json" "$repo_root" "$path_value"

echo "installed $dest"
echo "config    $config_dir/config.json"
open "$dest"
