---
type: guide
title: Verify Sessions
description: Drive and prove the session list, the transcript page and the error page, without starting a real agent.
tags: [verification, dashboard, sessions]
timestamp: 2026-12-29
scope: claude
---

# Sessions

## What it is

Every captured Claude session as a searchable list, with a page for each transcript. The same page holds a chat box that starts a real agent.

- Pages: `/sessions`, `/sessions/$id`, `/sessions/$id/errors`
- API: the `/api/sessions` routes, and `/api/chat` for the chat box
- Source: `stacks/claude/admin/src/routes/sessions.tsx`, `session-detail.tsx` and `session-errors.tsx` beside it, `stacks/claude/admin/src/components/SessionsSidenav.tsx`, `stacks/claude/core/src/sessions.ts`

## Reach it

Click `role=link[name="Sessions transcripts"]` in the side navigation.

## Drive it

Start the app as in [README.md](README.md). Use the desktop size for steps 1 to 6.

1. Open `/sessions`.
2. Fill `role=searchbox[name="Search sessions"]` with `session 12`.
3. Click `role=button[name="Resolve: Demo session 12"]`.
4. Click `role=button[name="Move back to Active: Demo session 12"]`, then empty the search box.
5. Click `role=link[name=/^Demo session 1 /]`.
6. Click `role=group[name="Transcript view"] >> role=button[name="Raw"]`, then `role=link[name=/^Errors/]`.
7. Go to `/sessions` at phone width.

## Proof

1. The list has `12` under Active and `0` under Resolved, newest first. The chat box is disabled, and a note says `Chat is unavailable`.
2. One session is left, and the foot reads `1 active · 0 resolved of 12`.
3. The session moves to Resolved, and the foot reads `0 active · 1 resolved of 12`.
4. The foot reads `12 active · 0 resolved`.
5. The page is `/sessions/dede000000000001`. The tiles read `1` task, `2` tools, `1` error and a peak context of `13,000`. The transcript ends `done: Demo result 1`.
6. The raw view starts `# Session dede000000000001`. The next page is headed `1 error` and shows `EACCES: permission denied`.
7. The list and the search box are on screen, and the disabled chat box is below them when you scroll down. The page does not scroll sideways.

## Gotchas

- **Check that the chat box is disabled before touching this page.** An enabled one starts a real agent with permission to run commands. It is disabled because `env.sh` points the server at a `claude` command that does not exist.
- Resolved is stored in the browser, not on the server. A new browser session starts with none.
- The error page says `full turn unavailable`, because the seeded request does not contain the failed call.
- **Not checked:** starting, continuing and stopping a chat. That needs a real Claude login and spends real tokens.
