---
type: guide
title: Feature map
description: How to start claude's dashboard on made-up data beside a running one, and which file says how to drive and prove each main feature.
tags: [verification, dashboard]
timestamp: 2026-12-29
scope: claude
---

# Feature map

How to reach, drive and prove each feature in the running app. Read the matching file before you verify a change, and update it in the same PR when the feature changes.

| Feature | File | Start at |
| --- | --- | --- |
| Overview | [overview.md](overview.md) | `/` |
| Trends | [trends.md](trends.md) | `/trends` |
| Context size | [context-size.md](context-size.md) | `/context` |
| Sessions | [sessions.md](sessions.md) | `/sessions` |
| Advice | [advice.md](advice.md) | `/advice` |

Each file has the same five parts: **What it is**, **Reach it**, **Drive it**, **Proof**, **Gotchas**.

## Start the app

A real dashboard may be running on this machine and carrying live Claude sessions, so never drive this map against ports 8787, 8788 or 5173. These steps use made-up data, server port 18788 and admin port 15173. Run them from the worktree root, after `bash scripts/bootstrap-worktree.sh`.

1. Write the data. The command refuses a directory that is not empty, so remove an old one first (step 5).

   ```bash
   node scripts/seed-verify-data.mjs /tmp/claude-proxy-verify
   ```

2. Start both servers. Load `env.sh` in the same call: it is what keeps the app away from the real logs, the hosted stores, the live proxy and the `claude` command.

   ```bash
   . /tmp/claude-proxy-verify/env.sh && my-command-tools app start --health http://127.0.0.1:15173/
   ```

3. Prove both are up. The first command must print `"logDir":"/tmp/claude-proxy-verify/logs"` and `"sidecarCount":14`. The second must print `200`.

   ```bash
   curl -s http://127.0.0.1:18788/api/health
   curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:15173/
   ```

4. Open `http://127.0.0.1:15173/`, not `localhost`: the write routes accept that origin only.

5. Clean up when done, and before starting again on fresh data.

   ```bash
   my-command-tools app stop
   rm -rf /tmp/claude-proxy-verify
   ```

## The data

Twelve sessions, `Demo session 1` to `Demo session 12`: four on each of the days three and two days ago, two yesterday, two today. Odd ones ran on `sonnet-5`, even ones on `opus-5`. Each sent one request, except session 12, which sent three. Sessions 1 and 2 each hit the same error.

## Conventions

- Locators are written as Playwright's `role=button[name="Save"]`, from the page's own accessible names. `A >> B` means B inside A.
- Phone width is 390 x 844. Desktop is 1280 x 800. On a phone the side navigation is behind `role=button[name="Open navigation"]`.
- "Today" is the day in New York, whatever the browser's time zone.
- The Overview's internet card asks net's server, which this setup does not start. Its "unreachable" note and the browser console error behind it are expected.
