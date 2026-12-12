#!/bin/bash
# Builds `Claude Notch.app` into stacks/claude/notch/.build/ with SwiftPM alone (no Xcode).
# The bundle's Info.plist carries the MAIN checkout's root as ClaudeNotchRepoRoot, even when this
# runs from a worktree, because the services it supervises must run from the main checkout.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
notch="$(cd "$here/.." && pwd)"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

# The first line of --git-common-dir is the main checkout's .git, whichever worktree this is.
common_dir="$(git -C "$notch" rev-parse --path-format=absolute --git-common-dir)"
repo_root="$(dirname "$common_dir")"
if [ ! -f "$repo_root/stacks/claude/proxy/proxy.ts" ]; then
  echo "build-app: $repo_root does not look like the claude-proxy checkout" >&2
  exit 1
fi

version="$(tr -d '[:space:]' < "$notch/Support/VERSION")"
app="$notch/.build/Claude Notch.app"

swift build -c release --package-path "$notch"
bin_dir="$(swift build -c release --package-path "$notch" --show-bin-path)"
binary="$bin_dir/ClaudeNotch"
[ -x "$binary" ] || { echo "build-app: $binary was not produced" >&2; exit 1; }

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/ClaudeNotch"
sed -e "s|__VERSION__|$version|g" -e "s|__REPO_ROOT__|$repo_root|g" \
  "$notch/Support/Info.plist.template" > "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"

codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "built $app (version $version, repo root $repo_root)"
