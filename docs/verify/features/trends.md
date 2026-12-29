---
type: guide
title: Verify Trends
description: Drive and prove the blended trends page, its metric carousel and the page behind each metric.
tags: [verification, dashboard, usage]
timestamp: 2026-12-29
scope: claude
---

# Trends

## What it is

Every Overview statistic day by day, and one figure per statistic for the whole window, weighted by volume.

- Pages: `/trends`, `/trends/$metric`
- API: `/api/trends`, `/api/summary`
- Source: `stacks/claude/admin/src/routes/trends.tsx`, `trend-detail.tsx` beside it, `stacks/claude/admin/src/components/TrendCarousel.tsx`, `stacks/claude/core/src/trends.ts`

## Reach it

Click `role=link[name="Trends blended"]` in the side navigation. Each Overview tile also links to its own `/trends/$metric` page.

## Drive it

Start the app as in [README.md](README.md). Use the desktop size for steps 1 to 5.

1. Open `/trends`.
2. Click `role=region[name="Trend graphs"] >> role=button[name="Requests"]`.
3. In `role=combobox[name="Model these trends cover"]`, choose `opus-5`, then `All models` again.
4. Click `role=table >> role=link[name="Est. cost"]`.
5. Click `role=group[name="Models plotted"] >> role=button[name="opus-5"]`.
6. Go to `/trends` at phone width.

## Proof

1. The `All trends, blended` table has thirteen rows. Real input tokens reads `53,000` per day over `4` days, and Est. cost reads `$0.095`.
2. The `Requests` button is pressed and the counter beside the buttons reads `10 / 13`.
3. With `opus-5`, Real input tokens reads `33,500`. With `All models` it reads `53,000` again.
4. The page is `/trends/cost`. The `By day` table lists four days, newest first: `$0.134`, `$0.049`, `$0.098`, `$0.098`.
5. The `opus-5` button is pressed, and the `By day` table gains a column for it.
6. The page itself does not scroll sideways.

## Gotchas

- "Requests" reads `4` per day in the blended table, though 14 requests over 4 days is 3.5. The display rounds.
- The carousel hides the cards outside its frame from assistive technology, so a role locator finds only the cards on show. Use the buttons or the table to reach a metric.
- **Not checked:** days whose digest is already finalized in the archive. The seed writes no archive, so the note about days a model filter cannot split never appears.
