---
type: spec
title: Repository tooling
description: Why the lint, formatting, merge, blame and worktree-bootstrap configuration is shaped the way it is, so a reader can tell a deliberate setting from drift.
tags: [monorepo, tooling, lint, git, worktree]
timestamp: 2026-12-22
scope: all
---

# Repository tooling

The rules an agent needs on every task are in [AGENTS.md](../../AGENTS.md). This document
holds the reasons behind them. Read it before changing any of the configuration below.

## Biome

Configured in [biome.json](../../biome.json) and pinned to 2.5.6. The file is strict JSON and
cannot carry comments, so its reasons are recorded here.

- **`!**/logs` prunes the log directories.** They hold captured audit JSON with non-UTF-8
  bytes. The leading `**` makes the pattern match a stack's log directory as well as the root
  one. On 2.5.6, `!logs` and `!logs/**` were both measured to prune without UTF-8 or permission
  errors. An earlier note claimed otherwise and went stale unnoticed, so measure again after a
  Biome upgrade.
- **`style/noNonNullAssertion` is off.** It fired at 255 sites, nearly all caused by
  `noUncheckedIndexedAccess`: the assertion is how an index access that is already
  bounds-checked gets narrowed.
- **Everything else is suppressed per site with a stated reason**, never turned off.

### The bare-size plugin

[no-bare-size.grit](../../stacks/claude/admin/lint/no-bare-size.grit) refuses a bare px in
`padding`, `margin`, `gap`, `font-size` and `border-radius`, because those values name a step of
the scale in [tokens.css](../../stacks/claude/admin/src/styles/tokens.css).

It applies to every stack's sheet and cannot be scoped to one. `plugins` is a top-level array,
and Biome 2.5.6 supports neither `overrides[].plugins` nor plugin suppression comments. A bare
px in a sibling stack is rewritten against a token that sheet already declares.

## The CSS flow-spacing gate

[check-css-flow-spacing.mjs](../../scripts/check-css-flow-spacing.mjs) requires the gap between
the page-level `.grid` and `.card` blocks to sit on the earlier sibling.

A `margin-top` on the later sibling fails silently. That spacing lives in `@layer layout`, and
`components` is declared after it, so a component sheet's `margin` shorthand resets the top
margin. No component sheet styles `.grid`, so a gap on the earlier sibling cannot be cancelled
that way.

The gate covers claude's sheet only. Codex's is a mirror carried in by fusion, and changing its
spacing is a visual change [ADR 0050](../adrs/0050-stack-scoped-environment-variables.md) rules
out. Runs of the same class, such as `.nav-group + .nav-group`, are outside the rule.

## The warn tiers for ox and codex

[ADR 0051](../adrs/0051-absorb-ox-into-the-shared-lint-gate.md) is the decision. The tier is a
countdown, not an exemption: `off` is invisible, and `warn` is a backlog that can only shrink.

- **ox** has three Biome rules at `warn` in the `stacks/ox-alpha/**` override, and its anti-slop
  rules at `warn` in its own oxlint config. Fixing them would change runtime behaviour, which
  the campaign that absorbed ox forbade.
- **codex** restates seven anti-slop rules at `warn`: the ones that still fire. Clearing them is
  not a lint fix. Most need input parsed at an I/O boundary or an open type replaced with a
  domain type, and both change what codex does with malformed input.
- **`noUnusedImports` and `noBarrelFile` stay out of the ox override.** They are already `warn`
  repo-wide, so listing them would suggest a ratchet that cannot tighten anything.

The ox override is expected to be empty by the end of campaign 3.

## The changelog merge driver

[.gitattributes](../../.gitattributes) sets `merge=union` on `CHANGELOG.md`, because every
branch prepends to the same lines and would otherwise always conflict. Its comment explains why
the pattern matches at any depth.

- Union is safe only for this file's shape: one bullet per line, with headings that already
  repeat. Never apply it to code.
- It resolves without asking. A branch that rewrites an existing entry ends up with both
  versions, so read the top of the file again after such a merge.
- It relies on `## [Unreleased]` being the only release heading. Revisit it when the first
  release is cut.

## The blame ignore list

[.git-blame-ignore-revs](../../.git-blame-ignore-revs) hides commits that only reformatted code,
and its comments record each one. Git config is per clone, so the file does nothing until
`blame.ignoreRevsFile` is set. [bootstrap-worktree.sh](../../scripts/bootstrap-worktree.sh) sets
it for the whole clone, main checkout included.

On a branch cut before the file existed, `git blame` fails with `could not open object name
list`. Merge forward, or unset the config while on that branch.

## Worktree bootstrap

[bootstrap-worktree.sh](../../scripts/bootstrap-worktree.sh) links the gitignored files a fresh
worktree lacks, rebuilds the skill links and installs dependencies.

- **Environment files fall back to their pre-fusion paths.** Updating a checkout past the
  relocation does not move an ignored file, so an older device still holds them at the old
  paths. Drop the fallbacks once every device has moved them.
- **A file found at neither path is only reported as a skip.** The processes then run on
  defaults instead of failing, so read the script's output.
- **Only the root `logs/` is linked.** claude's proxy and server read `stacks/claude/logs/`, so a
  worktree sees none of the main checkout's captures unless `LOG_DIR` points there.
- **`--print-verify-contract` prints JSON and does nothing else.** It answers from the main
  checkout and from outside a repository, because `/verify` asks from there. The boot command it
  names, [dev-boot.sh](../../scripts/dev-boot.sh), waits for the API before starting Vite, so one
  health URL covers both. Its routes cover claude's source only, so a diff confined to another
  stack skips verification. There is no login, because the server binds to localhost and the
  dashboard has no auth.

## Project skills

Skills are tracked under `.agents/skills/`. `.claude/skills/` is only where Claude Code looks
for them, so it is gitignored and rebuilt as relative links by
[link-project-skills.sh](../../scripts/link-project-skills.sh). Relative links make each worktree
use its own branch's skills.
