# Claude and GPT widget for iPhone

A [Scriptable](https://scriptable.app) widget that shows what [Claude Notch](../notch/README.md)
shows for one provider: its usage gauges, plus today's and the last seven days' cost. Add it
once for Claude and once for GPT, and put the two in a Smart Stack to swipe between them. It is
one JavaScript file you paste into Scriptable. You don't need Xcode or an app of your own.

Each widget reads two routes from its provider's server, the same ones Notch reads. It changes
nothing on the server, and it never adds Claude and GPT numbers together.

| Provider | Server on the Mac | Routes |
|---|---|---|
| Claude | claude's, `127.0.0.1:8788` | `GET /api/usage`, `GET /api/trends?days=7` |
| GPT | codex's, `127.0.0.1:4319` | `GET /api/usage`, `GET /api/digests?days=7` |

## How the phone reaches the servers

Both servers bind `127.0.0.1` only, and that stays as it is. Tailscale Serve on the Mac gives
the phone a way in: it listens on the Mac's tailnet address and forwards to localhost. Only
devices on your tailnet can connect, and that is the only access control. The servers have no
auth of their own.

Run these once on the Mac, the first for Claude and the second for GPT. They persist across
reboots:

    tailscale serve --bg --https=8443 8788
    tailscale serve --bg --https=8444 4319

Claude is then at `https://<mac-name>.<tailnet-name>.ts.net:8443` and GPT at the same name on
port `8444`. `tailscale serve status` prints the exact URLs. To stop serving:

    tailscale serve --https=8443 off
    tailscale serve --https=8444 off

HTTPS on Serve needs MagicDNS and HTTPS certificates turned on for the tailnet (admin console,
DNS page). The first request after setup can take a few seconds while the certificate is
issued.

## Install

1. Install [Scriptable](https://apps.apple.com/app/scriptable/id1405459188) from the App Store,
   and Tailscale on the phone, signed in to the same tailnet as the Mac.
2. In Scriptable, tap **+**, paste the contents of [`claude-widget.js`](claude-widget.js) and
   name the script (for example `Usage`). Both widgets use this one script.
3. Set the base URLs. Either edit `BASE_URL` (Claude) and `GPT_BASE_URL` at the top of the
   script, or leave them and put the URL in each widget's **Parameter** field.
4. Tap ▶ in Scriptable to check Claude. It shows the medium layout as a preview. ▶ has no
   Parameter, so to check the GPT address, open `https://<mac-name>.<tailnet-name>.ts.net:8444/api/usage`
   in Safari on the phone. It should show JSON.
5. Add a widget: long-press the home screen, add a widget, pick Scriptable and choose small or
   medium. Then long-press the new widget, tap **Edit Widget**, pick the script and fill in
   **Parameter**.

To update later, paste the new file over the old one. That replaces the two URLs at the top
too, so set them again if you edited them.

### The Parameter field

| Parameter | Widget |
|---|---|
| empty, or `claude` | Claude, at `BASE_URL` |
| `gpt` | GPT, at `GPT_BASE_URL` |
| `gpt https://studio.tail1234.ts.net:8444` | GPT, at that URL |
| `claude https://studio.tail1234.ts.net:8443` | Claude, at that URL |
| `https://studio.tail1234.ts.net:8443` | Claude, at that URL |

Put a space between the provider and the URL, and no path after the port. Capitals in the
provider name don't matter.

### Swipe between the two in a Smart Stack

1. Add two Scriptable widgets of the same size. iOS stacks only widgets of equal size.
2. Set the script on both, with Parameter `claude` on one and `gpt` on the other. Check that
   each shows its own name at the bottom left.
3. Long-press one and drag it onto the other. Swipe up and down on the stack to switch.
4. iOS also switches stacks by itself. To stop that, long-press the stack, tap **Edit Stack**
   and turn **Smart Rotate** off. Turn **Widget Suggestions** off there too if you don't want
   iOS adding other widgets.

### Side by side on the Lock Screen

Lock Screen widgets cannot be stacked, so place two next to each other. Long-press the Lock
Screen, tap **Customize**, and tap the widget row under the clock. Add two Scriptable widgets,
circular or rectangular, then tap each one to pick the script and set its Parameter to `claude`
or `gpt`. The row holds two rectangular, four circular, or one rectangular and two circular.

They are marked **C** and **G**, as in Claude Notch. The inline slot above the clock holds one
widget, so it can show only one provider.

## What each size shows

| Size | Shows | Provider |
|---|---|---|
| Small | 5h and weekly gauges, today's and 7-day cost | name at the bottom left |
| Medium | every window's gauge with time to reset, today's and 7-day cost with request counts | name at the bottom left |
| Lock Screen circular | a ring for the window closest to its limit | C or G above the percentage |
| Lock Screen rectangular | 5h and weekly percent, today's cost | C or G at the start |
| Lock Screen inline | the window closest to its limit and today's cost | C or G at the start |

Claude has a third window, for Fable, which only medium has room for. GPT has no Fable window.

Gauge colors follow the server's pace status: green for safe, yellow for on pace, orange for
aggressive, red for exhausted. "Today" is the server's day, in Eastern time, the same as
Notch and the dashboard. "7 days" is today plus the six days before it.

## How GPT differs

- **Limits are as old as the last Codex request.** OpenAI sends them with each reply and nothing
  polls for them. Once that request is over five minutes old, small, medium and rectangular say
  `last request <time>`. Circular shows the time below the percentage, and inline says
  `as of <time>`, or `has reset since <time>` for a window that has reset.
- **A window that has reset since then shows 0% used and "has reset".** The circular widget
  has room only for a `↺` beside the G. GPT use outside the proxy makes the 0% wrong until the
  next Codex request corrects it.
- **A `+` after a cost means it is incomplete.** Some requests used a model with no known price,
  and the total leaves them out. Medium also counts them, for example `3 unpriced`.

[ADR 0081](../../../docs/adrs/0081-notch-shows-gpt-from-passively-captured-limits.md) has the
reasons.

## When the server does not answer

Each provider's last successful read is saved in Scriptable's documents folder, Claude's in
`claude-widget-cache.json` and GPT's in `gpt-widget-cache.json`. Neither widget reads the
other's file. If a request fails, the widget draws its saved reading and says how old it is:

| Size | Sign of a saved reading |
|---|---|
| Small, medium | an orange `as of <time>` replaces "updated" at the bottom |
| Lock Screen circular | pause bars above the percentage and the time below it |
| Lock Screen rectangular | `as of <time>` on the last line; 5h and weekly share the first |
| Lock Screen inline | `as of <time>` right after the percentage, before the cost |

The time is when the widget last read the numbers. GPT limits can be older than that, and then
both times are shown. Small, medium and rectangular say `as of 3:42 PM · limits 1:05 PM`. Inline
puts the limits' time after the percentage and the cost's time after the cost. Circular shows
only the limits' time.

A reading from another day shows its date. The circular and inline widgets then show only the
date, for example `Dec 11`, because there is no room for both. If iOS cuts the inline text short,
the end of the cost goes first.

The circular widget shows only usage, so it is marked only when the usage request failed. The
other sizes are marked when either request failed, with the older time if both did.

With no saved reading, small and medium show "No reading yet". The Lock Screen sizes show a dash
in place of the number, and no time.

To check this on your phone:

1. Add the Lock Screen widgets and wait until they show numbers.
2. Turn Tailscale off on the phone.
3. When iOS next refreshes them, usually within an hour, each one should show the time of its
   last reading.

## Limits

- **iOS decides when the widget refreshes.** The script asks for a refresh after 15 minutes,
  but iOS usually refreshes every 15 to 60 minutes, and less often when battery is low.
  Running the script in Scriptable shows a fresh reading at once; the widget catches up when
  iOS next refreshes it.
- **The Mac must be awake and running the provider's server.** A sleeping Mac answers nothing,
  and the widget shows its last reading. Notch keeps both servers running while you are logged in.
- **Tailscale must be connected on the phone.** With the VPN off, the widget shows its last
  reading.

## Testing

`pnpm --filter @agent-proxy/claude-widget test` runs the pure parts (day keys, cost sums, cache
fallback and formatting) under Node against Notch's fixtures. It also runs the whole script for
all five sizes and both providers, online and offline, against the stand-ins for Scriptable's objects in
[`scriptable-fakes.mjs`](scriptable-fakes.mjs). Those record what is drawn, not how iOS lays it
out, so check the look on the phone.
