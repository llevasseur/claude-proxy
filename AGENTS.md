# Repository Agent Instructions

## Repository map

One pnpm workspace holding four stacks. The first three were separate repositories until the
`monorepo-fusion` campaign absorbed them.

| Stack | Path | Packages | What it proxies |
|---|---|---|---|
| claude | `stacks/claude/` | `proxy`, `server`, `core`, `admin` | Anthropic / Claude Code |
| codex | `stacks/codex/` | `proxy`, `server`, `packages/core`, `apps/admin` | OpenAI |
| ox-alpha | `stacks/ox-alpha/` | `proxy`, `server`, `packages/core`, `apps/admin` | OpenAI Responses |
| net | `stacks/net/` | `packages/server` | Internet wire-byte spend over its own SQLite corpus; proxies nothing |

- Every package is scoped `@agent-proxy/<stack>-<package>`: `@agent-proxy/claude-server`,
  `@agent-proxy/codex-proxy`, `@agent-proxy/ox-core`. Bin names are not scoped.
- **Only claude's stack is flattened, and the asymmetry is deliberate.** Flattening codex would
  break its script paths and the directory anchor
  [ADR 0054](docs/adrs/0054-each-stack-keeps-its-own-corpus-root.md) relies on.
- **ox-alpha is a clean-room rebuild of codex, so the two look alike on purpose.** Where a plan
  leaves a mechanic open, port codex's and cite it. Where neither docs nor code settles a real
  choice, record an unratified needs-human decision instead of picking silently.
- net's hourly collector is a timer inside its server process. A LaunchAgent or other always-on
  component is out of scope ([ADR 0072](docs/adrs/0072-collector-residency.md)).
- **`stacks/claude/notch` is a SwiftPM macOS app, not a pnpm package**, so `verify` never builds
  or tests it. Use `pnpm notch:build` and
  `swift test --package-path stacks/claude/notch`. See
  [its README](stacks/claude/notch/README.md).
- **`stacks/claude/ios` is an Xcode project, the native iPhone and Apple Watch apps and their
  widgets**, and neither `verify` nor CI builds it. It shares Notch's `NotchCore`, so a change
  there needs the Notch, iPhone and watch tests. Commands are in
  [its README](stacks/claude/ios/README.md).
- `docs/` is an OKF bundle: features, specs, ADRs, roadmap and wayfinder campaigns. Query it with
  `okq` before re-deriving a decision from source. `okq` does not index `docs/history/`, the
  commit maps from the absorbed repositories.

### Inside the claude stack

- The server dispatches on pathname in `stacks/claude/server/src/server.ts`; the `build*`
  handlers are in `api.ts` beside it, and the SQLite code is in `db/`.
- **An admin page is a new file in `stacks/claude/admin/src/routes/` plus one line in
  `routes/registry.ts`.** The file exports `route`, and `nav` if it belongs in the side rail.
  There is no file-based routing and no generated route tree. Three things there are deliberate:
  - `ROUTES` and `STATIONS` are `as const`. A plain array loses which paths exist, which
    silently weakens `<Link to>` and `useParams`.
  - A `nav` is written `as const satisfies NavEntry`, never `: NavEntry`, for the same reason.
  - The import cycle between `registry`, the pages and `route-root` is harmless, because every
    edge is read lazily.
- The proxy writes to `stacks/claude/logs/`, which holds roughly today only.

### Rules for every stack

- **Install is the whole build for cores and proxies.** Cores export TypeScript source, node
  strips the types, and no `dist` exists. Explicit `.ts` import extensions are deliberate.
- Keep every proxy and core free of runtime dependencies.
- Keep core deterministic: no Node modules, environment, clock, filesystem, database or network.
- Final sanitized audit sidecars are the source of truth. SQLite is rebuildable state.
- Never persist request bodies, response bodies, prompts, tool data, credentials, cookies or
  arbitrary headers.
- Node 22.18 or newer, pnpm 11.5.2.
- Tests sit beside their package, never in a top-level `test/`: vitest for servers and cores,
  `node --test` for proxies. claude's admin has no tests; `typecheck` is its only gate.

## Running and ports

`pnpm zellij` opens one stack's processes in a session. `pnpm proxy`, `pnpm server` and
`pnpm admin` start them individually: from the repository root for claude, and from the stack
directory for codex and ox-alpha. net has only `pnpm server`. Layouts, default ports and the variable
each one reads are in [.zellij/README.md](.zellij/README.md).

- **Change no default port**, including the ones that collide: claude's and ox's servers share
  `8788`, and all three admins share `5173`. Override with the scoped variables instead
  ([ADR 0050](docs/adrs/0050-stack-scoped-environment-variables.md)).
- claude's proxy and server do not validate their port, unlike the other stacks. Adding the
  check would make a launch that works today throw.
- claude's layout also runs net's server, because claude's admin reads it and hours it is down
  are lost for good.
- Relative paths in a stack's env file resolve against that stack's root (ADR 0054).

## Toolchain

The reasons behind these rules are in
[docs/specs/repository-tooling.md](docs/specs/repository-tooling.md). Read it before changing
lint, git or bootstrap configuration.

- `my-command-tools verify` runs every gate except `pnpm anti:slop` (oxlint), which CI also
  requires, so run that separately. Narrower: `pnpm check` (Biome plus the package-name, docs and
  CSS gates), `pnpm typecheck` and `pnpm test`. `pnpm format` fixes formatting.
- Suppress a lint rule per site with a stated reason; do not turn it off.
- **A bare px size fails lint in every stack's CSS.** Use a `--space-N`, `--text-N` or
  `--radius-N` token, or add a named one if no step fits. The plugin cannot be scoped to one
  stack.
- **In claude's CSS, the gap between `.grid` and `.card` goes on the earlier sibling**, as
  `.grid:has(+ .card) { margin-bottom: … }`. A `margin-top` on the later one gets silently reset.
- **ox and codex have rules at `warn` as a countdown, not an exemption**
  ([ADR 0051](docs/adrs/0051-absorb-ox-into-the-shared-lint-gate.md)). A rule returns to `error`
  when its count reaches zero, and every file a ticket touches must pass at `error`. Never use
  `off`. Clearing codex's tier changes runtime behaviour, so it is not a lint fix.
- `CHANGELOG.md` uses `merge=union`. If your branch rewrote an existing entry, re-read the top of
  the file after a merge, because both versions survive.
- `git blame` needs `git config blame.ignoreRevsFile .git-blame-ignore-revs` once per clone. The
  worktree bootstrap sets it. Add only commits that changed no behaviour to that file.
- Edit project skills under `.agents/skills/`, never `.claude/skills/`, which holds generated
  links. `pnpm skills:link` surfaces a new one.

## Working efficiently

- Send independent reads and searches together. Read a file once, then only the ranges you still
  need. Diff all paths in one call.
- Use absolute paths. Point tools at a root with `git -C <path>` or
  `my-command-tools <verb> --cwd <path>` (the flag goes after the verb) instead of `cd`.
- **Filter by the scoped package name**: `pnpm --filter @agent-proxy/claude-server <script>`.
  pnpm answers an unscoped name with a warning and exit 0.
- **Add `--silent` before `--filter` when parsing a script's `--json`.** Otherwise pnpm's own
  lines can break the parser.
- Prefix `LC_ALL=C` to `sed` or `grep` over `logs/`, which holds non-UTF-8 bytes.
- Do not read `@{u}` on a branch that may never have been pushed. Push with `-u` first, or
  tolerate the missing upstream.
- Quote globs meant for the program; the shell is zsh, and an unmatched one aborts the command.
- Set a long timeout for installs, full test runs and `verify`. Run servers and watchers in the
  background with a log file.

## Verifying a change in the app

- **Before verifying a change to claude's dashboard, read
  [docs/verify/features/README.md](docs/verify/features/README.md) and the matching file.** It
  starts the app on made-up data beside a running one. Update that file in the same PR when the
  feature changes.

## Known failures

- **`ERR_MODULE_NOT_FOUND`, or missing env files, in a worktree:** it was never
  bootstrapped. Run `bash scripts/bootstrap-worktree.sh` inside it and read the output, since a
  missing env file is only reported as a skip. Nothing needs building.
- **claude's dashboard is empty in a worktree:** bootstrap links only the root `logs/`, not
  `stacks/claude/logs/`. Set `LOG_DIR` to the main checkout's `stacks/claude/logs`.
- **`'main' is already used by worktree`:** create the branch with
  `my-command-tools worktree begin --branch <type>/<summary>`, which cuts it from `origin/main`.
- **`the branch '<name>' is not fully merged`:** confirm the work reached origin or its PR merged
  before deleting. Do not escalate to `-D`, which discards the commits.
- **`1Password: failed to fill whole buffer`:** an unapproved signing prompt; nothing was
  committed. Retry once after approval. Never bypass signing.
- **`must be a collaborator` from `gh`:** the wrong account is active. Run
  `my-command-tools identity --select`, or use REST.

## Worktrees

- **Assume every worktree here was created outside the session tool**, especially after a
  compaction. `This session is not the owner of the worktree` is therefore final; do not retry.
- To remove one, step out with `ExitWorktree({action: "keep"})`, then run
  `my-command-tools worktree end --branch <branch>` from outside it. If it refuses because the
  branch is not on origin, push. If another live session holds it, leave it and report the path.
- If that command does not apply, check `git worktree list --porcelain` for a lock, and check for
  uncommitted and unpushed work, before `git worktree remove <absolute path>`.

## Refused commands

- A refusal is usually about the command's shape. If the operation is safe, retry the smallest
  exact command once. Never change permission settings or allowlists to get past it.
- These shapes get refused: a read captured in `$(...)`, a read chained to a mutation, and a
  server started with `&` plus `sleep`. Run each part as its own call, and use background mode
  for the server.
- Issue checkout, pull and branch deletion as individual calls.
- **A refused PR merge or remote-branch deletion is final.** Report it and carry on. Do not
  re-express it through `gh api` or another token.
