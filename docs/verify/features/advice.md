---
type: guide
title: Verify Advice
description: Drive and prove today's advice, the session suggestions and the flag that marks a suggestion done.
tags: [verification, dashboard, advice]
timestamp: 2026-12-29
scope: claude
---

# Advice

## What it is

Coaching worked out from the captures without a model: advice on today's usage, and suggestions for each group of ten sessions. A person flags a suggestion as done, skipped or dismissed.

- Pages: `/advice`, `/advice/sessions/$bucket`
- API: `/api/summary`, `/api/sessions/suggestions`, `/api/sessions/suggestions/status` (the write)
- Source: `stacks/claude/admin/src/routes/advice.tsx`, `suggestion-bucket.tsx` beside it, `stacks/claude/core/src/advice.ts`, `stacks/claude/core/src/suggestions.ts`, `stacks/claude/server/src/suggestion-status.ts`

## Reach it

Click `role=link[name="Advice coaching"]` in the side navigation.

## Drive it

Start the app as in [README.md](README.md). Use the desktop size for steps 1 to 6.

1. Open `/advice`.
2. Click `role=button[name=/unchanged since/]`.
3. Click `role=link[name=/^Sessions 1–10/]`. The name holds an en dash.
4. Click `role=button[name="Done"] >> nth=0`.
5. Reload the page.
6. Click `role=button[name="Hide resolved"]`.
7. Go to `/advice` at phone width.

## Proof

1. `Session suggestions` reads `12 sessions in 2 windows of 10`. The `Sessions 1–10` row lists two suggestions and ends `2/2 open`.
2. The card `"Bash" dominates your tool payload` opens, and the button now reads `Hide 1 unchanged since` and yesterday's date.
3. The page is `/advice/sessions/1`. The first suggestion is `Guardrails refused calls these sessions needed`, seen in `Demo session 1` and `Demo session 2`.
4. The first `Done` button is pressed, and the line beside `Suggestions` adds `1 done · 0 skipped · 0 dismissed`.
5. Both are still there after the reload, so the server stored the flag.
6. The first suggestion goes away and the button reads `Show resolved (1)`.
7. The `Sessions 1–10` row now ends `1/2 open`, and the page does not scroll sideways.

## Gotchas

- `Ideas` reads `Failed to load`, because the ideas live in a hosted store that `env.sh` turns off. That is expected here.
- The flag is written to `suggestion-status.json` in the log directory. Against the real logs it would change a real record.
- Flagging a rule `Done` also affects how later windows report the same rule. Start on fresh data before repeating these steps.
- **Not checked:** the ideas summary with data, and the badges a judging agent adds. Both need records this setup does not have.
