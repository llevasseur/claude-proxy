# Claude Notch

A macOS menu-bar-less utility that lives at the notch. Hover it to see the 5-hour and weekly
usage gauges and today's cost, on one tab for Claude and one for GPT. Collapsed, it shows
whichever window is closest to trouble, marked C or G. It starts at login and keeps claude's and
codex's proxy and server running. It reads claude's `/api/usage`, `/api/usage/stream` and
`/api/trends`, and codex's `/api/usage`, `/api/usage/stream` and `/api/digests`. On an iPhone:
[`../ios`](../ios/README.md), a native app, with an Apple Watch app inside it, that shares
`NotchCore` and shows Claude only, and
[`../widget`](../widget/README.md), a Scriptable script with one widget per provider. Background: [docs/features/notch-app.md](../../../docs/features/notch-app.md)
and ADRs [0080](../../../docs/adrs/0080-notch-app-supervises-claude-proxy-and-server.md) and
[0081](../../../docs/adrs/0081-notch-shows-gpt-from-passively-captured-limits.md).

This is a SwiftPM package, not a pnpm package: no Xcode project, no `package.json`, and
`pnpm verify` does not build or test it. Swift 6 toolchain (the Command Line Tools are
enough) and macOS 14 or newer.

## Install

From the main checkout, in a shell where `node` (22.18 or newer) and `pnpm` work:

    pnpm notch:install

It builds the app, quits a running copy, copies `Claude Notch.app` to `~/Applications`,
writes the config below and launches it. The app turns on launch at login the first time it
runs; the gear menu toggles it.

Other commands: `pnpm notch:build` (the `.app` in `stacks/claude/notch/.build/` only),
`pnpm notch:dev` (`swift run` with `--preview`; add `--proxy-off gpt` to see it with that proxy
switched off), and
`bash stacks/claude/notch/scripts/supervisor-selftest.sh` (see Testing).

### Reinstall after a pull

Off by default. In the main checkout, in a shell where `node` and `pnpm` work:

    pnpm notch:auto-install        # turn it on
    pnpm notch:auto-install:off    # turn it off

A `git pull` on `main` that changes `stacks/claude/notch` then runs `pnpm notch:install` in the
background. The pull does not wait for it, and a failed install does not fail the pull. Output goes
to `~/Library/Logs/ClaudeNotch/auto-install.log`.

**Each install restarts the app and the proxies and servers it started, so the Claude proxy is down
for about 2 to 3 seconds.** It does not wait for the proxy to be idle, so a request in progress is
cut off. If the build fails, the running app is left alone, because `install.sh` builds before it
quits the app. The hook does not retry. Run `pnpm notch:install` yourself, or let the next pull that
changes the app do it.

- It skips other branches, worktrees, and a Mac without `~/Applications/Claude Notch.app`, so
  `pnpm notch:uninstall` is not undone by the next pull.
- Only one install runs at a time, including one you start by hand. Pulls that arrive during an
  install share one more after it, which is dropped if `main` is no longer checked out by then.
- The install does not see variables exported in the shell that pulled, such as `LOG_DIR`.
- pnpm may run `pnpm install` in the main checkout first when the pull also changed dependencies.
- It is a `post-merge` hook in `.git/hooks`, so a local `git merge` into `main` sets it off too. A
  pull that has to rebase local commits does not, because git runs no `post-merge` hook then.
- Turning it on changes nothing if a `post-merge` hook already exists or `core.hooksPath` is set.
  Neither command touches the hook once you have edited it.
- The hook keeps the PATH of the shell that turned it on, so it works from a shell with a bare one.
  Turn it on again after moving `node` or `pnpm`.
- macOS may ask whether the app that ran the pull can control Claude Notch. Until you allow it, the
  install cannot quit the running app and stops there.

## Uninstall

    pnpm notch:uninstall

It disables the login item, quits the app and removes it from `~/Applications`. Config and
logs stay, and the script prints where they are.

## Where things live

| What | Path |
|---|---|
| App | `~/Applications/Claude Notch.app` |
| Config | `~/Library/Application Support/ClaudeNotch/config.json` |
| Logs | `~/Library/Logs/ClaudeNotch/{proxy,server,admin,codex-proxy,codex-server}.log` |
| App lifecycle | `~/Library/Logs/ClaudeNotch/lifecycle.log` |
| Reinstalls after a pull | `~/Library/Logs/ClaudeNotch/auto-install.log` |
| LaunchAgent fallback | `~/Library/LaunchAgents/dev.claude-proxy.notch.plist` |

`config.json` keys: `repoRoot` (the main checkout, never a worktree), `path` (the PATH given
to the services; an app started at login has only launchd's bare PATH, which is why install
captures yours), and optional `proxyPort`, `serverPort`, `adminPort` (defaults 8787, 8788,
5173), `codexProxyPort`, `codexServerPort` (8026, 4319) and `loginItemMechanism` (`"launchAgent"` skips SMAppService). The file is re-read every
10 seconds, so a fix takes effect without relaunching. Ports set here are passed to the
services as `CLAUDE_PROXY_PORT`, `CLAUDE_SERVER_PORT` and `ADMIN_PORT`. codex's two are always
passed, as `CODEX_PROXY_PORT` and `CODEX_SERVER_PORT`, so they win over the root `.env`.

## The GPT tab

- Codex must go through the proxy: `~/.codex/config.toml` needs a provider whose `base_url` is
  `http://127.0.0.1:8026/backend-api/codex`.
- Limits arrive in the response headers of those requests. Nothing polls for them, so the top row
  gives the age of the last request once it is over five minutes old.
- A window that has reset since that request shows 100% left. GPT use outside the proxy, or a
  request cancelled midway, makes that wrong until the next finished request corrects it.
- Cost uses the Standard rates in `stacks/codex/packages/core/src/pricing.ts`. A request whose
  model is not listed there is counted as "unpriced" and left out of the total.

## How services are handled

- Every 10 seconds each port is probed: `GET /api/health` for a server, a TCP connect for a
  proxy (it has no health route, and a request to it is forwarded upstream).
- A port that answers is **adopted**: shown as running, never started again, never stopped by
  the app.
- A port that does not answer is started with `pnpm` from the repo root (`pnpm --filter
  @agent-proxy/claude-proxy start` and likewise for `claude-server`, `codex-proxy` and
  `codex-server`), each in its own process group so quitting stops `pnpm` and the `node` under it.
- An exited service is restarted after a growing delay. After 5 quick failures it shows the
  last log line and stops retrying until you restart services from the menu.
- "Open dashboard", on the Claude tab and in the gear menu, opens `http://localhost:5173/`, starting `pnpm admin` first if nothing answers.
- "Manage services" off stops what the app started and stops it starting anything.
- "Claude proxy" and "GPT proxy" in the gear menu switch one proxy off and on. The choice is
  remembered and the server stays up. That provider's tab goes away and the collapsed notch ignores
  it until the proxy is switched on again. Clients still pointed at that proxy get connection
  errors, because nothing falls back to the provider. A proxy the app only adopted is labelled
  "running externally", its switch is locked, and its tab stays.

net-server is not managed.

## Handing the ports to zellij

`pnpm zellij` asks the app for the ports before it opens its panes. `scripts/zellij.sh` runs
the installed binary with `--release-services claude`, and the running app stops claude's proxy
and server if it started them and spawns neither for 90 seconds. `stacks/codex/scripts/zellij.sh`
does the same with `codex`. The other stack's services keep running. The panes bind the ports, and the app
adopts them on its next 10 second check. Services the app only adopted are not touched, so
the call does nothing when zellij was started first.

When the app is installed but not running, `scripts/zellij.sh` starts it after that step with
`open -g "$HOME/Applications/Claude Notch.app" --args --yield-services`. That flag makes a fresh
launch spawn nothing for the same 90 seconds, so the panes still bind the ports and the app
adopts them. Without it, an app that died would stay gone until the next login.

When the zellij session ends, the app waits for an adopted service to stay silent for three
checks (about 30 seconds) and then starts it again itself. That wait is also what keeps a
`tsx watch` restart inside a pane from losing its port to the app.

Only those two scripts do this. Start the services any other way while the app
owns them and they fail with `EADDRINUSE`; turn "Manage services" off in the gear menu or
quit the app first.

If the app is force-quit, its services can keep running. The next launch adopts them.

## Troubleshooting

- **The app is not running and nothing says why.** Read the last lines of
  `~/Library/Logs/ClaudeNotch/lifecycle.log`. Each launch, quit request and its reason (gear
  menu, logout, restart, shutdown, or a quit sent by another process), SIGTERM, SIGINT and
  SIGHUP, sleep and wake, and the process exit gets a line. If the last line is something
  other than `process exit`, the process was killed outright (SIGKILL or a crash), so check
  `~/Library/Logs/DiagnosticReports` next. A signal now quits the app the ordinary way, which
  also stops the services it started.
- **A service shows failed with "No repo root configured" or "not a claude-proxy checkout".**
  Run `pnpm notch:install` from the main checkout, or fix `repoRoot` in `config.json`.
- **"pnpm not found on PATH".** Add pnpm's directory to `path` in `config.json`, or reinstall
  from a shell where `pnpm` works.
- **A service shows failed with a log line.** Open the log from the menu ("Show logs") or
  read `~/Library/Logs/ClaudeNotch/<name>.log`.
- **Launch at login does not take effect.** Check System Settings, General, Login Items. If
  the app is listed as awaiting approval, approve it. To force the LaunchAgent route, set
  `"loginItemMechanism": "launchAgent"` and toggle launch at login off and on. Never have
  both active: toggling always removes the other.
- **After rebuilding, the login item stops working.** An ad-hoc signature changes with each
  build. Toggle launch at login off and on, or run `pnpm notch:install` again.

## Testing

`swift test --package-path stacks/claude/notch` runs the core tests.
`scripts/supervisor-selftest.sh` runs the supervisor against a fake repo, a fake `pnpm` and
ports 18787 to 18790 under a scratch HOME: spawn, restart, switching a proxy off and on,
adoption, give-up, and that quitting reaps the grandchild processes. It touches nothing real.

`scripts/auto-install-selftest.sh` runs the pull hook in a scratch clone with a scratch HOME and a
fake `pnpm` that only records its arguments. It builds and installs nothing.
