# Dev session layouts, and the ports

Four zellij layouts, one per stack, each opening that stack's processes in a `dev` tab
plus a spare shell. Launch one with `pnpm zellij` from the stack whose session you want —
the root script starts claude's, `stacks/codex`, `stacks/ox-alpha` and `stacks/net` start
their own. Claude opens proxy, server, admin **and net's server**; codex and ox each open
proxy, server and admin; net opens only its own server, because it has one process — the
collector lives inside it (decision internet-spend 005).

All four layouts live here rather than under their stacks, and that move repaired
something rather than tidying it. Each stack's `scripts/zellij.sh` resolves
`git rev-parse --show-toplevel` and `cd`s there, which after fusion is the *monorepo*
root, and then asks for `.zellij/<stack>.kdl` — a path that did not exist until these
files arrived. Both sibling launchers were broken on arrival and are not any more.

| Layout | Launched by | Panes run from |
|---|---|---|
| [claude-proxy.kdl](claude-proxy.kdl) | `pnpm zellij` | the monorepo root, except the net pane's `cwd "stacks/net"` |
| [codex-proxy.kdl](codex-proxy.kdl) | `stacks/codex` → `pnpm zellij` | `cwd "stacks/codex"` |
| [ox-alpha-proxy.kdl](ox-alpha-proxy.kdl) | `stacks/ox-alpha` → `pnpm zellij` | `cwd "stacks/ox-alpha"` |
| [net-server.kdl](net-server.kdl) | `stacks/net` → `pnpm zellij` | `cwd "stacks/net"` |

The sibling layouts pin `cwd` per pane because a bare `pnpm proxy` at the monorepo
root resolves to the *root* script, which is claude's. `cwd` also keeps each script's
own relative paths working — ox's proxy script is
`node --env-file-if-exists=proxy/.env …`, resolved against the working directory, so
from anywhere else it finds no `.env` and silently falls back to a default.

**A stack that grows more processes grows more panes in its own layout, not a second
layout.** codex recorded this for the Plane rung of its ladder and it is the rule for all
three: one session per stack is what makes `pnpm zellij` mean the same thing everywhere,
and a second layout for the same stack splits that stack's processes across two sessions
nobody starts together.

**claude's layout carries one pane that is not claude's, and the reason is consumption
rather than ownership.** claude's admin is the only reader net-server has — the Overview's
internet-spend card and the `/internet` page both fetch it at `8531` — so a claude session
without it shows "net-server unreachable" where the spend should be, and because the
hourly collector is a timer inside that same process (decision internet-spend 005), the
hours it was down stay missing from the corpus afterwards. Starting it beside the reader
is what makes both go away. `net-server.kdl` still exists and still opens net alone: that
is the session for working on the net stack, and it is the one to launch when claude's
processes are not wanted. Neither layout is a second layout *for the same stack*, so the
rule above is intact — a consumer pane crosses stacks, and the thing it forbids is
splitting one stack's processes in two.

Claude Notch starts claude's and codex's proxy and server at login. Those two launchers ask it
to release their own stack's ports first; see
[its README](../stacks/claude/notch/README.md#handing-the-ports-to-zellij).

## The defaults

These are the ports the code actually binds today, read from source rather than from a
specification. **Nothing here is a target to converge on: change no number.** ADR 0050
struck "allocate nine distinct ports" — that was a remedy for a collision fusion did not
create, and renumbering would itself be the runtime change the fusion campaign forbids.

| stack | proxy | server | admin |
|---|---|---|---|
| claude | 8787 | 8788 | 5173 |
| codex | 8026 | 4319 | 5173 |
| ox-alpha | 8807 | 8788 | 5173 |
| net | — | 8531 | — |

Which name each one reads, and where the default is written:

| | variable read | falls back to | default in |
|---|---|---|---|
| claude proxy | `CLAUDE_PROXY_PORT` | `PORT` | `stacks/claude/proxy/config.ts` |
| claude server | `CLAUDE_SERVER_PORT` | `PORT` | `stacks/claude/server/src/config.ts` |
| codex proxy | `CODEX_PROXY_PORT` | `PROXY_PORT` | `stacks/codex/proxy/src/config.ts` |
| codex server | `CODEX_SERVER_PORT` | `PORT` | `stacks/codex/server/src/config.ts` |
| ox proxy | `OX_PROXY_PORT` | `PROXY_PORT` | `stacks/ox-alpha/proxy/src/config.ts` |
| ox server | `OX_SERVER_PORT` | `SERVER_PORT` | `stacks/ox-alpha/server/src/config.ts` |
| net server | `NET_SERVER_PORT` | `PORT` | `stacks/net/packages/server/src/config.ts` |

The three admin ports are Vite's, set in each stack's `vite.config.ts`: claude reads
`ADMIN_PORT` from its admin `.env` or the environment, falls back to `5173`, and keeps
`strictPort`, so it refuses to drift and fails loudly instead; codex sets `5173`; ox sets
nothing and takes Vite's own default, which is `5173` too. Moving claude's admin off
`5173` also means setting the server's `CHAT_ALLOWED_ORIGINS` to the new origin, or every
chat POST answers 403.

net's server reads one more name: `NET_ALLOWED_ORIGINS`, a comma-separated list of
origins allowed to `PUT /api/config`, defaulting to
`http://localhost:5173,http://127.0.0.1:5173`; its GETs answer open CORS regardless.
It also honors `NET_DB_PATH` for the database location — see
`stacks/net/packages/server/src/db.ts`.

**All six of ADR 0050's scoped names exist.** `CODEX_SERVER_PORT` (ticket 05),
`OX_PROXY_PORT` and `OX_SERVER_PORT` (ticket 06) arrived with the absorption tickets, and
ticket 22 added `CLAUDE_PROXY_PORT`, `CLAUDE_SERVER_PORT` and `CODEX_PROXY_PORT`. Each
keeps its bare name as a fallback scoped to its own package, so a stack launched exactly
as it is launched today resolves exactly as it did — **no default in the table above
moved**, and ADR 0050 now describes this repository rather than a state it had not
reached.

**claude's proxy and server validate nothing, and that is the one asymmetry worth
knowing.** Neither package had a config module at all before ticket 22: `Number()` of a
bad value yields `NaN` and `listen` decides. The siblings all range-check and throw, and
adopting that check would have turned a launch that works today into one that throws —
the runtime change ADR 0050 exists to avoid. So claude's two took the siblings'
*resolution order* and left the parsing alone, which is why claude's proxy has three
port cases in `stacks/claude/proxy/config.test.ts` where codex's proxy has four: the
fourth asserts a rejection claude deliberately does not perform.

## The two collisions, recorded rather than fixed

- **claude's server and ox's server both default to `8788`.**
- **All three admin dev servers default to `5173`.**

Both are **pre-existing**: running these repositories side by side before fusion already
collided in exactly this way, so fusion neither caused them nor is the occasion to fix
them. Under ADR 0050's boundary they are out of scope. What makes them survivable is the
scoped names above — `OX_SERVER_PORT=…` moves ox's server off `8788` without touching a
default, and `CLAUDE_SERVER_PORT=…` now does the same for claude's. In
practice whichever process binds second loses, which is why claude's admin sets
`strictPort` and says so rather than sliding to `5174`.
