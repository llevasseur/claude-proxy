# Claude widget for iPhone

A [Scriptable](https://scriptable.app) widget that shows what [Claude Notch](../notch/README.md)
shows: the 5-hour, weekly and Fable usage gauges, plus today's and the last seven days' cost.
It is one JavaScript file you paste into Scriptable. You don't need Xcode or an app of your
own.

It reads two routes from claude's server, the same ones Notch reads: `GET /api/usage` and
`GET /api/trends?days=7`. It changes nothing on the server.

## How the phone reaches the server

claude's server binds `127.0.0.1:8788` only, and that stays as it is. Tailscale Serve on the
Mac gives the phone a way in: it listens on the Mac's tailnet address and forwards to
localhost. Only devices on your tailnet can connect, and that is the only access control. The
server has no auth of its own.

Run this once on the Mac. It persists across reboots:

    tailscale serve --bg --https=8443 8788

The server is then at `https://<mac-name>.<tailnet-name>.ts.net:8443`. `tailscale serve status`
prints the exact URL. To stop serving:

    tailscale serve --https=8443 off

HTTPS on Serve needs MagicDNS and HTTPS certificates turned on for the tailnet (admin console,
DNS page). The first request after setup can take a few seconds while the certificate is
issued.

## Install

1. Install [Scriptable](https://apps.apple.com/app/scriptable/id1405459188) from the App Store,
   and Tailscale on the phone, signed in to the same tailnet as the Mac.
2. In Scriptable, tap **+**, paste the contents of [`claude-widget.js`](claude-widget.js) and
   name the script (for example `Claude`).
3. Set the base URL. Either edit `BASE_URL` at the top of the script, or leave it and put the
   URL in each widget's **Parameter** field (step 5). The parameter wins when both are set. Use
   no trailing path, for example `https://studio.tail1234.ts.net:8443`.
4. Tap ▶ in Scriptable to check it. It shows the medium layout as a preview.
5. Add the widget: long-press the home screen, **+**, Scriptable, choose small or medium, then
   long-press the new widget, **Edit Widget**, and pick the script. For the Lock Screen,
   customize it and add a Scriptable widget in the circular, rectangular or inline slot.

## What each size shows

| Size | Shows |
|---|---|
| Small | 5h and weekly gauges, today's and 7-day cost |
| Medium | every window's gauge with time to reset, today's and 7-day cost with request counts |
| Lock Screen circular | a ring for the window closest to its limit |
| Lock Screen rectangular | 5h and weekly percent, today's cost |
| Lock Screen inline | the window closest to its limit and today's cost |

Gauge colors follow the server's pace status: green for safe, yellow for on pace, orange for
aggressive, red for exhausted. "Today" is the server's day, in Eastern time, the same as
Notch and the dashboard. "7 days" is today plus the six days before it.

## When the server does not answer

Each successful read is saved to `claude-widget-cache.json` in Scriptable's documents folder.
If a request fails, the widget draws the saved reading and says when it was read:

| Size | Sign of a saved reading |
|---|---|
| Small, medium | an orange `as of <time>` label replaces the "updated" footer |
| Lock Screen circular | pause bars above the percentage and the time below it |
| Lock Screen rectangular | `as of <time>` on the last line; 5h and weekly share the first |
| Lock Screen inline | `as of <time>` right after the percentage, before the cost |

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
- **The Mac must be awake and running claude's server.** A sleeping Mac answers nothing, and
  the widget shows its last reading. Notch keeps the server running while you are logged in.
- **Tailscale must be connected on the phone.** With the VPN off, the widget shows its last
  reading.

## Testing

`pnpm --filter @agent-proxy/claude-widget test` runs the pure parts (day keys, cost sums, cache
fallback and formatting) under Node against Notch's fixtures. It also runs the whole script for
all five sizes, online and offline, against the stand-ins for Scriptable's objects in
[`scriptable-fakes.mjs`](scriptable-fakes.mjs). Those record what is drawn, not how iOS lays it
out, so check the look on the phone.
