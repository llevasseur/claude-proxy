---
type: feature
title: Claude Notch
description: A macOS notch utility that starts at login, keeps claude's and codex's proxy and server running, and shows usage gauges and cost for Claude and GPT on hover.
tags: [notch, macos, usage, deployment]
timestamp: 2026-12-30
scope: claude
---

# Claude Notch

## Summary

Claude Notch is a native app under [`stacks/claude/notch`](../../stacks/claude/notch/README.md).
It sits at the notch, shows usage gauges and cost on hover, and starts at login.

Decision records: [0080](../adrs/0080-notch-app-supervises-claude-proxy-and-server.md),
[0081](../adrs/0081-notch-shows-gpt-from-passively-captured-limits.md).

## Two providers

A tab each for Claude and GPT, with its own gauges, cost and service state. Nothing is summed
across them. The date range is shared, and the last tab used is remembered.

| | Claude | GPT |
|---|---|---|
| Server | claude's, 8788 | codex's, 4319 |
| Limits | polled every minute by claude's proxy | taken from the headers of each Codex request |
| Daily cost | `/api/trends` | `/api/digests` |

Each tab label carries that provider's tightest window. The collapsed notch shows the worse of
the two, with a C or a G. A provider whose server is down is ignored there while the other has a
current reading.

A GPT window that has reset since the last request shows 100% left, marked "has reset".

The [iPhone widget](../../stacks/claude/widget/README.md) shows the same numbers. Its Parameter
field picks the provider, and each provider has its own saved reading for when the Mac does not
answer. It shows percent used, not percent left, so a window that has reset reads 0%.

The [native iPhone app](../../stacks/claude/ios/README.md) and its widgets show Claude only. They
draw Notch's own dials, from `NotchCore`, and show percent left as Notch does. An Apple Watch app and
its Smart Stack widget come inside it and show the same three dials, without cost.

## Service supervision

The gauges are worth nothing after a reboot unless the proxies and servers are up, so the app
brings them up: claude's pair and codex's.

- **Probe.** Every 10 seconds, each server answers `GET /api/health`, and each proxy answers a
  TCP connect (it has no health route, and a request to it is forwarded upstream).
- **Adopt.** A port that answers is shown as running and left alone, including when a zellij
  pane started it. The app never stops what it adopted.
- **Start.** A port that does not answer is started with `pnpm`, from the main checkout, with
  output appended to `~/Library/Logs/ClaudeNotch/{proxy,server,codex-proxy,codex-server}.log` (copied aside and
  truncated past about 5 MB).
- **Restart.** An exited child is restarted with a growing delay. After 5 failures inside 30
  seconds each, the service shows `failed` with the last log line.
- **Quit.** The app stops the process groups it started, so `node` goes with `pnpm`.

"Manage services" in the gear menu turns spawning off and stops what the app started.

"Claude proxy" and "GPT proxy" below it switch one proxy off. The choice is remembered and the
server stays up. Clients pointed at a stopped proxy get connection errors. An adopted proxy
cannot be switched off here.

A provider whose proxy is switched off has no tab, and the collapsed notch ignores it. Switching
the proxy on brings both back, and reopens that tab if it was the last one used. With both off, the
collapsed notch shows no reading, and the open panel only says to turn a proxy on in the gear menu.
"Open dashboard" is in the gear menu too, so it stays reachable without the Claude tab.

## Keeping the panel open

The pin keeps the panel open when the pointer leaves and when another window is clicked. Clicking
the notch itself pins too, and either one unpins. Esc also closes the panel while it has the
keyboard, which it loses once another window is clicked.

## Launch at login

`SMAppService.mainApp` first; a LaunchAgent at
`~/Library/LaunchAgents/dev.claude-proxy.notch.plist` when it throws. The app enables it on
first run, and the gear menu toggles it.

## Install

    pnpm notch:install     # build, copy to ~/Applications, write config, launch
    pnpm notch:uninstall   # login item, app; logs and config stay
    pnpm notch:build       # the .app only, in stacks/claude/notch/.build
    pnpm notch:dev         # swift run with --preview

Config lives at `~/Library/Application Support/ClaudeNotch/config.json`:
`repoRoot`, `path` (the PATH given to children), and optional `proxyPort`, `serverPort`,
`adminPort`, `codexProxyPort` and `codexServerPort`. A login item has only launchd's bare PATH, which is why `path` is written at
install time.

### Reinstall after a pull

`pnpm notch:auto-install`, run once in the main checkout, writes a `post-merge` hook.
`pnpm notch:auto-install:off` removes it. With it on, a `git pull` on `main` that changes
`stacks/claude/notch` runs `pnpm notch:install` in the background and logs to
`~/Library/Logs/ClaudeNotch/auto-install.log`.

Each install restarts the app and the services it started, which takes the Claude proxy down for
about 2 to 3 seconds. It does not wait for an idle proxy. A failed build leaves the running app
alone. What it skips, and the hook setups it refuses, are in the
[README](../../stacks/claude/notch/README.md#reinstall-after-a-pull).

## Limits

- It does not supervise net-server or ox-alpha.
- The GPT tab has no dashboard button. codex's dashboard shares port 5173 with claude's.
- `pnpm zellij` asks the app to release that stack's proxy and server before opening its
  panes, and the app adopts the panes' processes afterwards. When the app is installed but
  not running, `pnpm zellij` starts it with `--yield-services`, so it waits for the panes
  instead of taking their ports. Its own launches, quits and their reasons, and termination
  signals go to `~/Library/Logs/ClaudeNotch/lifecycle.log`. Starting the services any
  other way while the app owns them collides on their ports. Turn "Manage services" off or
  quit the app first.
