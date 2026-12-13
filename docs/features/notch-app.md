---
type: feature
title: Claude Notch
description: A macOS notch utility that starts at login, keeps claude's proxy and server running, and shows usage gauges and cost on hover.
tags: [notch, macos, usage, deployment]
timestamp: 2026-12-12
scope: claude
---

# Claude Notch

## Summary

Claude Notch is a native app under [`stacks/claude/notch`](../../stacks/claude/notch/README.md).
It sits at the notch, shows usage gauges and cost on hover, and starts at login. It reads
the dashboard server's `/api/usage`, `/api/usage/stream` and `/api/trends`; it changes
nothing on the server.

Decision record: [0080](../adrs/0080-notch-app-supervises-claude-proxy-and-server.md).

## Service supervision

The gauges are worth nothing after a reboot unless the proxy and server are up, so the app
brings them up.

- **Probe.** Every 10 seconds, the server answers `GET /api/health`, and the proxy answers a
  TCP connect (it has no health route, and a request to it is forwarded upstream).
- **Adopt.** A port that answers is shown as running and left alone, including when a zellij
  pane started it. The app never stops what it adopted.
- **Start.** A port that does not answer is started with `pnpm`, from the main checkout, with
  output appended to `~/Library/Logs/ClaudeNotch/{proxy,server}.log` (copied aside and
  truncated past about 5 MB).
- **Restart.** An exited child is restarted with a growing delay. After 5 failures inside 30
  seconds each, the service shows `failed` with the last log line.
- **Quit.** The app stops the process groups it started, so `node` goes with `pnpm`.

"Manage services" in the gear menu turns spawning off and stops what the app started.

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
`repoRoot`, `path` (the PATH given to children), and optional `proxyPort`, `serverPort` and
`adminPort`. A login item has only launchd's bare PATH, which is why `path` is written at
install time.

## Limits

- It does not supervise net-server.
- `pnpm zellij` asks the app to release the proxy and server it started before opening its
  panes, and the app adopts the panes' processes afterwards. When the app is installed but
  not running, `pnpm zellij` starts it with `--yield-services`, so it waits for the panes
  instead of taking their ports. Its own launches, quits and their reasons, and termination
  signals go to `~/Library/Logs/ClaudeNotch/lifecycle.log`. Starting the services any
  other way while the app owns them collides on their ports. Turn "Manage services" off or
  quit the app first.
