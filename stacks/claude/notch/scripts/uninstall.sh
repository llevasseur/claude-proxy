#!/bin/bash
# Removes Claude Notch: running copy, login item, installed app. Logs and config stay.
set -euo pipefail

label="dev.claude-proxy.notch"
app="$HOME/Applications/Claude Notch.app"
log_dir="$HOME/Library/Logs/ClaudeNotch"
config_dir="$HOME/Library/Application Support/ClaudeNotch"

quit_app() {
  if pgrep -x ClaudeNotch > /dev/null; then
    osascript -e "tell application id \"$label\" to quit" || true
    for _ in $(seq 1 20); do
      pgrep -x ClaudeNotch > /dev/null || break
      sleep 0.5
    done
  fi
  if pgrep -x ClaudeNotch > /dev/null; then
    echo "uninstall: Claude Notch is still running; quit it and run this again" >&2
    exit 1
  fi
}

# Quit first so the services it started are stopped by its own shutdown path.
quit_app

# Unregister the login item through the app itself: SMAppService cannot be called from a shell.
# The app's entry point must call LoginItem.handleCommandLine before creating any UI; the wait
# is bounded so a build without that hook cannot hang this script.
if [ -x "$app/Contents/MacOS/ClaudeNotch" ]; then
  "$app/Contents/MacOS/ClaudeNotch" --disable-login-item &
  pid=$!
  for _ in $(seq 1 20); do
    kill -0 "$pid" 2> /dev/null || break
    sleep 0.5
  done
  if kill -0 "$pid" 2> /dev/null; then
    echo "uninstall: the app did not handle --disable-login-item; stopping it" >&2
    kill "$pid"
  fi
  wait "$pid" || echo "uninstall: --disable-login-item exited non-zero (see above)" >&2
  quit_app
fi

# The LaunchAgent fallback, in case the app could not remove it.
rm -f "$HOME/Library/LaunchAgents/$label.plist"
launchctl bootout "gui/$(id -u)/$label" || echo "uninstall: no loaded launchd job $label (expected)"

rm -rf "$app"
echo "removed $app"
echo "kept logs   $log_dir"
echo "kept config $config_dir"
