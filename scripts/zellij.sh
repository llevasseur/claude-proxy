#!/usr/bin/env bash

set -euo pipefail

REPO_ROOT="$(git rev-parse --show-toplevel)"
SESSION_NAME="claude-proxy-$$"

cleanup() {
  zellij kill-session "${SESSION_NAME}" >/dev/null 2>&1 || true
}

trap cleanup EXIT HUP INT TERM

cd "${REPO_ROOT}"

# The panes inherit this shell's env, and no pane reports an unconfigured
# CLAUDE_PROXY_STORE. Check before zellij takes over the screen; warn only, since
# the proxy and dashboard panes work without the store.
if ! env_report="$(bash scripts/proxy-store-env.sh --check 2>&1)"; then
  printf '%s\n\n' "${env_report}" >&2
  echo "environment incomplete — features that read the transcript store stay broken until this is fixed." >&2
  if [ -t 0 ]; then
    printf 'Press Enter to launch anyway, or Ctrl-C to fix it first: ' >&2
    read -r _ || true
  fi
fi

# The notch app starts the proxy and server at login when nothing else has, and then holds
# their ports — every pane below would fail with EADDRINUSE. Ask it to stop the ones it
# started; it adopts the panes' processes once they answer, and takes the services back
# after this session ends. A no-op when the app is not installed, not running, or only
# adopted what it found.
#
# An installed app that is not running is launched here, because its login item only fires
# at the next login, which can be months away. `--yield-services` makes it spawn nothing for
# the hand-over window, so the panes still bind the ports first and the app adopts them.
# See stacks/claude/notch/README.md.
notch_app="${HOME}/Applications/Claude Notch.app"
notch_bin="${notch_app}/Contents/MacOS/ClaudeNotch"
if [ -x "${notch_bin}" ]; then
  "${notch_bin}" --release-services claude >&2 ||
    echo "Claude Notch did not release its services — panes may fail with EADDRINUSE; quit it from its gear menu." >&2
  if ! pgrep -x ClaudeNotch >/dev/null; then
    echo "Claude Notch was not running — starting it." >&2
    open -g "${notch_app}" --args --yield-services ||
      echo "Could not start Claude Notch — see ~/Library/Logs/ClaudeNotch/lifecycle.log." >&2
  fi
fi

unset ZELLIJ ZELLIJ_SESSION_NAME
zellij --new-session-with-layout .zellij/claude-proxy.kdl options \
  --session-name "${SESSION_NAME}" \
  --on-force-close quit
