---
type: adr
title: The notch app is a native SwiftPM login item that supervises claude's proxy and server
description: Claude Notch lives under stacks/claude/notch with no Xcode project, starts at login, adopts services that already run and otherwise starts them. It adds no server or API change.
tags: [notch, macos, deployment, launchd, supervision]
timestamp: 2026-12-12
scope: claude
decided-by: user
ratified: true
needs-human: false
---

# The notch app is a native SwiftPM login item that supervises claude's proxy and server

## Context

The operator asked for a macOS notch utility that starts at login and shows usage gauges and
cost on hover. After a reboot that is only worth anything if the proxy and the dashboard
server are up, and today they are started by hand in a zellij session.

[0072](0072-collector-residency.md) put a LaunchAgent out of scope for the net collector,
because an unattended run should not choose an always-on machine-side component. This
decision differs in one respect: the operator asked for exactly that component.

## Decision

1. **A native SwiftPM package at `stacks/claude/notch`, with no Xcode project.** The machine
   class has the Command Line Tools and no Xcode. `scripts/build-app.sh` runs
   `swift build -c release` and assembles the `.app` by hand, then signs it ad hoc. The
   directory has no `package.json` on purpose, so `pnpm -r --if-present` (and with it
   `verify`, `build` and `test`) never reaches it. Its build and `swift test` sit outside
   `verify`.
2. **It is a login item.** It registers through `SMAppService.mainApp` and falls back to a
   per-user LaunchAgent when that throws. The login item is **requested by the human**, not
   chosen by an unattended run.
3. **It supervises claude's proxy and server, and nothing else.** net-server is still not
   supervised, so the ADR 0072 limitation (net data exists only while net-server runs)
   stands unchanged. The Vite admin is started only on demand, when the dashboard is opened.
4. **Adoption over duplication.** At launch and every 10 seconds the app probes each port. A
   service that answers is adopted: shown as running, never spawned again and never stopped
   by the app. Only a service the app started is stopped on quit. A "Manage services"
   switch, persisted, turns spawning off.
5. **Children die with the app.** Each is started in its own process group and stopped by
   signalling the group, because `pnpm` spawns `node` and signalling pnpm alone can leave
   node running.
6. **No server or API change.** The app reads `/api/usage`, `/api/usage/stream` and
   `/api/trends`, plus `/api/health` to probe the server. The proxy has no health route, so
   it is probed with a TCP connect.

## Consequences

- While the app owns the services, anything else that starts them fails with `EADDRINUSE`.
  `pnpm zellij` is the case that matters, so `scripts/zellij.sh` runs the installed binary
  with `--release-services` first. The app stops what it started, spawns nothing for 90
  seconds, and adopts the panes' processes. It takes a service back only after an adopted
  one has been silent for three checks, so a pane restart does not lose its port.
- If the app is killed rather than quit, its children can outlive it. The next launch
  adopts them, so they are not duplicated, but the app then no longer stops them.
- The LaunchAgent fallback is not `launchctl bootstrap`ed when written, since `RunAtLoad`
  would start a second copy. It takes effect at the next login.
- Whether `SMAppService` works for an ad-hoc-signed app built without Xcode is unverified on
  this machine; the fallback exists so that failure is survivable.
