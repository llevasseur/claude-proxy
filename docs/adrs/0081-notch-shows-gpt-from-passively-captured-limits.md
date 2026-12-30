---
type: adr
title: The notch shows GPT beside Claude, from limits codex's proxy captures in passing
description: Claude Notch gets a tab per provider and supervises codex's proxy and server; GPT limits come from response headers on proxied requests, never from a poll.
tags:
  - notch
  - codex
  - usage
  - supervision
timestamp: 2026-12-30
decided-by: user
ratified: true
needs-human: false
scope: all
---

# The notch shows GPT beside Claude, from limits codex's proxy captures in passing

## Context

Claude Notch showed Claude's limits and cost only. The user asked for both providers, and for
codex's services to start by themselves the way claude's do
([ADR 0080](0080-notch-app-supervises-claude-proxy-and-server.md)).

The standalone `codex-proxy` repository had learned to read subscription limits from the
`x-codex-*` response headers on 2026-08-23. The fused copy in this repository never received
that work.

## Decision

- **One tab per provider.** Each reads its own server and nothing is added across them
  ([ADR 0064](0064-tokens-do-not-aggregate-across-providers.md)). The collapsed notch shows
  whichever window is closest to trouble, with the provider's initial.
- **codex's server answers in the notch's existing shapes.** `GET /api/usage`,
  `GET /api/usage/stream` and `GET /api/digests` match claude's `/api/usage`,
  `/api/usage/stream` and `/api/trends`. codex's own `/api/trends` keeps its shape for its
  dashboard.
- **GPT limits are captured, not polled.** Claude's proxy polls because Anthropic sends no limits
  on subscription replies. OpenAI does send them, so there is nothing to poll for. The proxy
  keeps the numbers from headers on requests that were happening anyway, and makes no request of
  its own. A refused request counts when it carries the headers, because a 429 may be the only
  response that says a limit has run out.
- **A window that has reset since the reading shows 100% left.** A request finished through the
  proxy since then would have brought a newer reading. The gauge says "has reset" where the reset
  time would be, because the next one is not known.
- **The app supervises codex's proxy and server** with the same adopt, start and restart rules.
  Each stack hands over its ports separately, so opening claude's zellij session does not stop
  the proxy Codex is using.

## Consequences

- After a quiet spell the GPT tab can show old numbers. The panel gives the age of the last
  request.
- GPT use that bypasses the proxy, such as the ChatGPT app, is invisible until a proxied request
  reports the new percentages. A window showing 100% left after a reset can be wrong for the same
  reason, or after a request cancelled midway, which leaves no record.
- GPT cost uses the published Standard rates. Fast-tier requests and cache writes cost more, and
  a sidecar records neither, so the figure reads low when either is used.
