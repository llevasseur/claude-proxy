#!/bin/bash
# Exercises auto-install.sh in a scratch clone, under a scratch HOME, with a fake `pnpm` that only
# records how it was called. Nothing is built or installed, and the real app, its proxies and this
# checkout's hooks are not touched.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/notch-auto-install.XXXXXX")" && pwd -P)"
trap 'rm -rf "$work"' EXIT

# A hook or an agent may have exported these for another repository.
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
export HOME="$work/home" GIT_CONFIG_GLOBAL="$work/gitconfig" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME/Applications/Claude Notch.app" "$work/bin dir"
git config --file "$GIT_CONFIG_GLOBAL" user.name selftest
git config --file "$GIT_CONFIG_GLOBAL" user.email selftest@example.invalid

cat > "$work/bin dir/pnpm" <<'SH'
#!/bin/bash
dir="$(cd "$(dirname "$0")/.." && pwd)"
mkdir "$dir/running" || echo overlap >> "$dir/overlaps"
echo "$* | $PWD | LOG_DIR=${LOG_DIR:-unset}" >> "$dir/calls"
sleep "$(cat "$dir/delay" 2> /dev/null || echo 0)"
rmdir "$dir/running"
if [ -f "$dir/fail" ]; then echo "boom: simulated build failure"; exit 1; fi
SH
printf '#!/bin/sh\nexit 0\n' > "$work/bin dir/node"
chmod +x "$work/bin dir/pnpm" "$work/bin dir/node"
user_path="$work/bin dir:/usr/bin:/bin:/usr/sbin:/sbin"
export PATH="$user_path"
[ "$(command -v pnpm)" = "$work/bin dir/pnpm" ] || { echo "the fake pnpm is not first on PATH" >&2; exit 1; }

log="$HOME/Library/Logs/ClaudeNotch/auto-install.log"
up="$work/upstream"
clone="$work/clone"
script="stacks/claude/notch/scripts/auto-install.sh"
hook="$clone/.git/hooks/post-merge"

git init -q -b main "$up"
mkdir -p "$up/stacks/claude/notch/scripts"
cp "$here/auto-install.sh" "$up/$script"
echo 0 > "$up/stacks/claude/notch/app"
echo 0 > "$up/other"
git -C "$up" add -A
git -C "$up" commit -qm base
git clone -q "$up" "$clone"

passed=0
ok() { passed=$((passed + 1)); echo "ok   $1"; }
fail() { echo "FAIL $1" >&2; [ ! -f "$log" ] || cat "$log" >&2; exit 1; }
calls() { if [ -f "$work/calls" ]; then wc -l < "$work/calls" | tr -d ' '; else echo 0; fi; }
finished() { if [ -f "$log" ]; then grep -cE -- '^--- .* (done|failed)' "$log" || true; else echo 0; fi; }
wait_finished() {
  for _ in $(seq 1 100); do
    [ "$(finished)" -lt "$1" ] || return 0
    sleep 0.1
  done
  fail "timed out waiting for install $1"
}
change() { # change <file>
  echo $RANDOM$RANDOM >> "$up/$1"
  git -C "$up" commit -qam "change $1"
}
# Skips have nothing to wait for, so give a wrongly started install time to show up.
expect_calls() { sleep 0.5; [ "$(calls)" = "$1" ] || fail "$2: $(calls) installs, expected $1"; ok "$2"; }

# Turning it on and off.
bash "$clone/$script" on > /dev/null
[ -x "$hook" ] || fail "on writes an executable hook"
bash "$clone/$script" on > /dev/null && ok "on twice is fine"
bash "$clone/$script" off > /dev/null
[ ! -e "$hook" ] || fail "off removes the hook"
bash "$clone/$script" off > /dev/null && ok "off twice is fine"

printf '#!/bin/sh\necho mine\n' > "$hook"
cp "$hook" "$work/mine"
if bash "$clone/$script" on 2> /dev/null; then fail "on accepted an existing hook"; fi
if bash "$clone/$script" off 2> /dev/null; then fail "off accepted an existing hook"; fi
cmp -s "$hook" "$work/mine" || fail "an existing hook was changed"
rm "$hook"
ok "an existing post-merge hook is refused and unchanged"

bash "$clone/$script" on > /dev/null
cp "$hook" "$work/hook"
echo 'echo added later' >> "$hook"
if bash "$clone/$script" off 2> /dev/null; then fail "off removed an edited hook"; fi
rm "$hook"
sed 's/^exit 0$/echo mine; exit 0/' "$work/hook" > "$hook"
if bash "$clone/$script" on 2> /dev/null; then fail "on overwrote a hook edited in the middle"; fi
if bash "$clone/$script" off 2> /dev/null; then fail "off removed a hook edited in the middle"; fi
rm "$hook"
ok "a hook edited at the end or in the middle is refused"

git -C "$clone" config core.hooksPath elsewhere
if bash "$clone/$script" on 2> /dev/null; then fail "on ignored core.hooksPath"; fi
git -C "$clone" config --unset core.hooksPath
[ ! -e "$hook" ] || fail "on wrote a hook although core.hooksPath is set"
ok "core.hooksPath is refused"

git -C "$clone" worktree add -q -b side "$work/side" 2> /dev/null
if bash "$work/side/$script" on 2> /dev/null; then fail "on accepted a worktree"; fi
ok "turning it on from a worktree is refused"

bash "$clone/$script" on > /dev/null

# Pulls that install.
change stacks/claude/notch/app
env -i HOME="$HOME" PATH=/usr/bin:/bin GIT_CONFIG_GLOBAL="$GIT_CONFIG_GLOBAL" \
  git -C "$clone" pull -q --ff-only 2> /dev/null
wait_finished 1
[ "$(cat "$work/calls")" = "notch:install | $clone | LOG_DIR=unset" ] || fail "wrong call: $(cat "$work/calls")"
ok "git pull --ff-only on a bare PATH installs from the checkout's root"

change stacks/claude/notch/app
LOG_DIR=leaked git -C "$clone" -c pull.rebase=true pull -q 2> /dev/null
wait_finished 2
if grep -q leaked "$work/calls"; then fail "the pulling shell's LOG_DIR reached the install"; fi
ok "the pulling shell's variables do not reach the install"
expect_calls 2 "a fast-forward with pull.rebase=true installs"

# Pulls that do not.
change other
git -C "$clone" pull -q --ff-only 2> /dev/null
expect_calls 2 "a pull that leaves the app alone is skipped"

git -C "$clone" pull -q --ff-only 2> /dev/null
expect_calls 2 "a pull with nothing new is skipped"

change stacks/claude/notch/app
git -C "$clone" pull -q --squash origin main > /dev/null 2>&1
expect_calls 2 "a squash pull, which moves no commit, is skipped"
git -C "$clone" reset -q --hard

mv "$HOME/Applications/Claude Notch.app" "$work/app"
git -C "$clone" pull -q --ff-only 2> /dev/null
expect_calls 2 "a machine without the app is skipped"
mv "$work/app" "$HOME/Applications/Claude Notch.app"

git -C "$clone" checkout -q -b topic
change stacks/claude/notch/app
git -C "$clone" pull -q --ff-only origin main 2> /dev/null
expect_calls 2 "another branch is skipped"

git -C "$clone" worktree add -q "$work/main-tree" main 2> /dev/null
git -C "$work/main-tree" pull -q --ff-only origin main 2> /dev/null
expect_calls 2 "a worktree on main is skipped"
git -C "$clone" worktree remove "$work/main-tree"
git -C "$clone" checkout -q main

# A slow install holds up neither the pull nor whoever reads its output, and later pulls wait.
echo 3 > "$work/delay"
started=$SECONDS
for _ in 1 2 3; do
  change stacks/claude/notch/app
  output="$(git -C "$clone" pull --ff-only 2>&1)"
done
[ $((SECONDS - started)) -lt 3 ] || fail "the pulls waited for the install"
case "$output" in *"in the background"*) ;; *) fail "the pull did not say it is installing" ;; esac
ok "three pulls return while the first install runs"
wait_finished 4
[ ! -e "$work/overlaps" ] || fail "two installs ran at once"
expect_calls 4 "the pulls made meanwhile share one install, after the first"

# The shell that pulled goes away, with everything in its process group.
echo 1 > "$work/delay"
change stacks/claude/notch/app
set -m
(git -C "$clone" pull -q --ff-only 2> /dev/null; sleep 30) &
puller=$!
set +m
for _ in $(seq 1 50); do [ "$(calls)" -lt 5 ] || break; sleep 0.1; done
kill -TERM -- "-$puller"
wait "$puller" 2> /dev/null || true
wait_finished 5
ok "the install outlives the process group that pulled"

# main is checked out when the pull is queued, and not when its turn comes.
for _ in 1 2; do
  change stacks/claude/notch/app
  git -C "$clone" pull -q --ff-only 2> /dev/null
  for _ in $(seq 1 50); do [ "$(calls)" -lt 6 ] || break; sleep 0.1; done
done
git -C "$clone" checkout -q topic
wait_finished 6
for _ in $(seq 1 50); do ! grep -q 'skipped: main' "$log" || break; sleep 0.1; done
grep -q 'skipped: main' "$log" || fail "a queued install did not notice the branch change"
expect_calls 6 "a queued install is dropped when main is no longer checked out"
git -C "$clone" checkout -q main

# A failed install.
echo 0 > "$work/delay"
touch "$work/fail"
change stacks/claude/notch/app
git -C "$clone" pull -q --ff-only 2> /dev/null || fail "a failed install failed the pull"
wait_finished 7
grep -q 'boom: simulated' "$log" && grep -q 'failed with exit 1' "$log" || fail "the failure is not in the log"
ok "a failed install is logged and the pull succeeds"

bash "$clone/$script" off > /dev/null
change stacks/claude/notch/app
git -C "$clone" pull -q --ff-only 2> /dev/null
expect_calls 7 "off stops it"

# install.sh itself, in a copy cut off before the step that quits the app, with a fake build.
manual="$work/manual/scripts"
git init -q "$work/manual"
mkdir "$manual"
sed '/^# Quit a running copy first/,$d' "$here/install.sh" > "$manual/install.sh"
if grep -qE 'osascript|ditto|pgrep|^open ' "$manual/install.sh"; then fail "the copy of install.sh is not cut off"; fi
echo 'echo reached the quit step' >> "$manual/install.sh"
cat > "$manual/build-app.sh" <<'SH'
[ ! -f "$HOME/fail-build" ] || exit 1
mkdir "$HOME/building" || echo overlap >> "$HOME/overlaps"
sleep 1
rmdir "$HOME/building"
SH
bash "$manual/install.sh" > "$work/first" &
first=$!
bash "$manual/install.sh" > "$work/second"
wait "$first"
grep -q reached "$work/first" && grep -q reached "$work/second" || fail "an install did not finish"
[ ! -e "$HOME/overlaps" ] || fail "two runs of install.sh overlapped"
ok "two runs of install.sh take turns"

touch "$HOME/fail-build"
if bash "$manual/install.sh" > "$work/failed"; then fail "install.sh hid a failed build"; fi
if grep -q reached "$work/failed"; then fail "install.sh went on after a failed build"; fi
ok "install.sh stops at a failed build, before it quits the app"

echo "$passed checks passed"
