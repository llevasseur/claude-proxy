#!/bin/bash
# Reinstalls Claude Notch after a pull on main changes it. Opt-in, through a post-merge hook.
#
#   auto-install.sh on     write .git/hooks/post-merge (main checkout only)
#   auto-install.sh off    remove it
#   auto-install.sh hook   what the hook calls: decide, then start `run` in the background
#   auto-install.sh run    the install itself, called with the lock held
set -euo pipefail

begin="# claude-notch auto-install: written by 'pnpm notch:auto-install'"
end="# end claude-notch auto-install"
notch_rel="stacks/claude/notch"
log="$HOME/Library/Logs/ClaudeNotch/auto-install.log"

die() {
  echo "auto-install: $*" >&2
  exit 1
}

# The last line carries a checksum of the rest, so a line added anywhere makes the hook not ours.
is_ours() {
  [ -f "$1" ] && [ ! -L "$1" ] &&
    [ "$(tail -n 1 "$1")" = "$end $(sed '$d' "$1" | cksum)" ]
}

# A stub, so pulls update the logic in place. It skips linked worktrees itself, since hooks are
# shared and a worktree's branch may carry another copy of this script. It keeps the enabling
# shell's PATH: the pulling shell's may be bare, and install.sh saves PATH for the services.
stub_body() {
  cat <<EOF
#!/bin/bash
$begin
PATH=$(printf '%q' "$PATH"):\$PATH:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
export PATH
if [ "\$(git rev-parse --absolute-git-dir)" = "\$(git rev-parse --path-format=absolute --git-common-dir)" ] &&
  [ -f $notch_rel/scripts/auto-install.sh ]; then
  /bin/bash $notch_rel/scripts/auto-install.sh hook
fi
exit 0
EOF
}

write_stub() {
  stub_body
  echo "$end $(stub_body | cksum)"
}

turn_on() {
  cd "$(dirname "${BASH_SOURCE[0]}")"
  local common hook hooks_path
  common="$(git rev-parse --path-format=absolute --git-common-dir)"
  hook="$common/hooks/post-merge"
  [ "$(git rev-parse --absolute-git-dir)" = "$common" ] ||
    die "this is a worktree. Run it in the main checkout, $(dirname "$common")"
  hooks_path="$(git config --get core.hooksPath || true)"
  [ -z "$hooks_path" ] ||
    die "core.hooksPath is set to $hooks_path, so git ignores .git/hooks. Nothing was changed."
  if [ -e "$hook" ] || [ -L "$hook" ]; then
    is_ours "$hook" || die "$hook already exists and is not this one. Nothing was changed."
  fi
  command -v node > /dev/null || die "node not found on PATH"
  command -v pnpm > /dev/null || die "pnpm not found on PATH"

  mkdir -p "$common/hooks"
  local tmp="$hook.notch.$$"
  write_stub > "$tmp"
  chmod +x "$tmp"
  mv "$tmp" "$hook"
  echo "on: a pull on main that changes $notch_rel now reinstalls Claude Notch"
  echo "    each install restarts the app and the proxies it started (about 2 to 3 seconds down)"
  echo "log $log"
  echo "off with: pnpm notch:auto-install:off"
}

turn_off() {
  cd "$(dirname "${BASH_SOURCE[0]}")"
  local hook
  hook="$(git rev-parse --path-format=absolute --git-common-dir)/hooks/post-merge"
  if [ ! -e "$hook" ] && [ ! -L "$hook" ]; then
    echo "already off: no $hook"
    return
  fi
  is_ours "$hook" || die "$hook is not the one this script wrote, or was edited. Nothing was changed."
  rm "$hook"
  echo "off: removed $hook"
}

on_main() {
  [ "$(git symbolic-ref --short -q HEAD || true)" = main ]
}

# Runs inside `git pull`, at the checkout's root.
on_merge() {
  on_main || return 0
  # A pull must not install an absent or uninstalled app.
  [ -d "$HOME/Applications/Claude Notch.app" ] || return 0
  local changed=0
  git diff --quiet ORIG_HEAD HEAD -- "$notch_rel" || changed=$?
  [ "$changed" = 1 ] || return 0

  local state="$HOME/Library/Application Support/ClaudeNotch"
  mkdir -p "$(dirname "$log")" "$state"
  touch "$(git rev-parse --absolute-git-dir)/notch-auto-install.pending"

  # In its own process group, so it neither holds up the pull nor dies with the shell. lockf waits
  # for a running install. The environment starts empty because `open` hands it to the app, which
  # hands it to the proxies: a LOG_DIR exported in the pulling shell would move their logs.
  set -m
  lockf -k "$state/auto-install.lock" /usr/bin/env -i \
    HOME="$HOME" USER="$(id -un)" LOGNAME="$(id -un)" SHELL="${SHELL:-/bin/zsh}" \
    LANG="${LANG:-en_US.UTF-8}" TMPDIR="$(getconf DARWIN_USER_TEMP_DIR)" PATH="$PATH" \
    /bin/bash "$notch_rel/scripts/auto-install.sh" run >> "$log" 2>&1 < /dev/null &
  echo "Claude Notch changed. Reinstalling it in the background, log: $log" >&2
}

run_install() {
  # Of the pulls queued during an install, the first installs the latest checkout and the rest
  # find the marker gone.
  rm "$(git rev-parse --absolute-git-dir)/notch-auto-install.pending" 2> /dev/null || return 0
  if ! on_main; then
    echo "--- $(date '+%Y-%m-%d %H:%M:%S') skipped: main was no longer checked out. Retry with: pnpm notch:install"
    return 0
  fi
  echo "--- $(date '+%Y-%m-%d %H:%M:%S') installing $(git rev-parse --short HEAD)"
  local code=0
  pnpm notch:install || code=$?
  if [ "$code" = 0 ]; then
    echo "--- $(date '+%Y-%m-%d %H:%M:%S') done"
  else
    echo "--- $(date '+%Y-%m-%d %H:%M:%S') failed with exit $code. Retry with: pnpm notch:install"
  fi
}

case "${1:-}" in
  on) turn_on ;;
  off) turn_off ;;
  hook) on_merge ;;
  run) run_install ;;
  *) die "usage: auto-install.sh on|off" ;;
esac
