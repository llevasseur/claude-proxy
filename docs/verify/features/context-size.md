---
type: guide
title: Verify Context size
description: Drive and prove the context-size table and its drill-down from thread to request to message.
tags: [verification, dashboard, context]
timestamp: 2026-12-29
scope: claude
---

# Context size

## What it is

How large the prompts sent to the model were, and what made them large. It drills down from a thread, to one of its requests, to one message.

- Pages: `/context`, `/context/thread/$threadId`, `/context/$file`, `/context/$file/message/$index`, `/context/$file/tool/$index`
- API: the `/api/context` routes
- Source: `stacks/claude/admin/src/routes/context*.tsx`, `stacks/claude/admin/src/context-window.ts`, `stacks/claude/core/src/context.ts`

## Reach it

Click `role=link[name="Context size prompt"]` in the side navigation. A session's Peak context tile opens the same request page.

## Drive it

Start the app as in [README.md](README.md). Use the desktop size for steps 1 to 6.

1. Open `/context`.
2. Click `role=columnheader[name="Peak input"]`.
3. Fill `role=searchbox[name="Search threads by opening prompt"]` with `task 12`.
4. Click `role=link[name=/Demo task 12/]`.
5. Click `role=row[name=/33,000/] >> role=link`.
6. Click `role=link[name="5"]`.
7. Go to `/context` at phone width.

## Proof

1. The tiles read `15,143` average, `13,000` median, `33,000` largest and `14` requests. The table has twelve threads.
2. An arrow moves to `Peak input`, and `Demo task 12` with `33,000 · peak` is the first row.
3. The line beside the box reads `1 of 12 · searching 12 recorded prompts`, and one row is left.
4. The page is headed `Thread`. It shows the prompt `Demo task 12: tidy the sample config`, `3` requests, a peak of `33,000` and a cost of `$0.120`.
5. The page is headed `Request breakdown`. `Why it was this large` lists `Tools (2 schemas)`, `System prompt` and `Conversation (5 messages)`, largest first.
6. The page is headed `Message #5` and shows `Demo follow-up 2`. `Next ›` is disabled.
7. The page does not scroll sideways. The threads table scrolls inside its card.

## Gotchas

- The search waits a quarter of a second after typing.
- The three regions of a request add up to a little less than 100%, because the rest of the body belongs to none of them.
- **Not checked:** the pager under the table, which appears only when a window holds more threads than fit one page.
- **Not checked:** the message for a request whose body was removed by retention. The seed keeps every body.
