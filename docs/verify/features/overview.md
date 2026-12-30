---
type: guide
title: Verify the Overview
description: Drive and prove the Overview's usage meters, stat tiles, model filter and day window.
tags: [verification, dashboard, usage]
timestamp: 2026-12-29
scope: claude
---

# Overview

## What it is

Today's Claude usage at a glance: allowance meters, thirteen stat tiles against the last active day, two charts, the heaviest tools and the top advice.

- Page: `/`
- API: `/api/summary`, `/api/usage`, `/api/trends`, and the `/stream` form of the first two
- Source: `stacks/claude/admin/src/routes/overview.tsx`, `stacks/claude/admin/src/metrics.ts`, `stacks/claude/core/src/digest.ts`, `stacks/claude/core/src/usage-limits.ts`

## Reach it

It is the start page. From anywhere else, click `role=link[name="Overview today"]` in the side navigation.

## Drive it

Start the app as in [README.md](README.md). Use the desktop size for steps 1 to 4.

1. Open `/`.
2. In `role=combobox[name="Model shown on this page"]`, choose `sonnet-5`.
3. Choose `All models` in the same box.
4. Click `role=group[name="Mini-chart window"] >> role=button[name="30d"]`.
5. Resize to phone width.
6. Click `role=link[name=/^Est. cost/]`.

## Proof

1. The line under the heading ends `4 requests`. The badge reads `Live`. The meters read `58% left` for the 5-hour window and `69% left` for the weekly one. The tiles read `82,000` for Real input tokens, `$0.134` for Est. cost and `4` for Requests.
2. The line under the heading ends `1 request`, and Real input tokens reads `13,000`. The meters do not change.
3. `4 requests` and `82,000` come back.
4. The `30d` button is pressed. The tiles keep their numbers, because they always show today.
5. The tiles stay readable and the page does not scroll sideways.
6. The page is `/trends/cost`, headed `Est. cost`.

## Gotchas

- An account with no 5-hour limit has no 5-hour meter. To see that, write `usage-live.json` into the seeded `logDir` with a current `fetchedAt` and the payload `{"five_hour":null,"limits":[{"kind":"weekly_all","group":"weekly","percent":31}]}`, then reload `/`. Only the weekly meter is left, and it reads `69% left`.
- The meters come from the allowance figures on the newest capture. The seed writes them, so they prove the meter and not Anthropic's numbers.
- **Not checked:** the internet spend card with data. It needs net's server, which measures this machine's real traffic.
- **Not checked:** the page updating by itself as a request is captured. That needs the proxy, which only forwards to the real Anthropic API.
