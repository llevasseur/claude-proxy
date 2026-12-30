# Claude Usage for iPhone

A small iPhone app and its widgets. They show what [Claude Notch](../notch/README.md) and the
[Scriptable widget](../widget/README.md) show for Claude: the 5-hour, weekly and Fable usage gauges, plus
today's and the last seven days' cost. The app is where you set the server's address and see the
current reading. The widgets come with it.

It reads `GET /api/usage` and `GET /api/trends?days=7` from claude's server and changes nothing
there.

You need a Mac with Xcode. It was built with Xcode 27.3 and tried in the iOS 27.3 Simulator. It
is set to accept iOS 17 or newer, but no older version has been tried, and neither has a real
iPhone.

## Try it in the Simulator

The Simulator is an iPhone that runs in a window on your Mac. It needs no Apple account.

1. Open `stacks/claude/ios/ClaudeUsage.xcodeproj` in Xcode.
2. At the top of the window, pick an iPhone, for example **iPhone 18 Pro**.
3. Press ▶ (or Command-R). Xcode builds the app and opens it.
4. Type `http://127.0.0.1:8788` as the server address and tap **Save**. The Simulator shares the
   Mac's network, so that is claude's server on this Mac.

Then add the widgets, the same way as on a phone:

- **Home Screen:** hold down on an empty spot, tap **Edit**, **Add Widget**, **Claude Usage**, and
  pick small or medium.
- **Lock Screen:** hold down on the Lock Screen and tap **Customize**. Tap the box for widgets
  and choose **Claude Usage** for the round and rectangular ones. Tap the date above the clock for
  the one-line one. In the Simulator, drag down from the top left corner to see the Lock Screen.

## Put it on your iPhone

Nobody has done this with this app yet, so a step may differ a little from what you see.

First the phone needs a way to reach the Mac. Follow
["How the phone reaches the servers"](../widget/README.md#how-the-phone-reaches-the-servers) in the
Scriptable widget's README (only the Claude half is needed), and install Tailscale on the phone. If the Scriptable widget already
works on your phone, this part is done.

Apple only runs apps that are signed, meaning marked as coming from a known developer. A free
Apple account is enough to sign an app for your own phone.

1. **Add your Apple account to Xcode.** In Xcode's menu open **Settings**, then **Accounts**, and
   sign in. Select the account, click **Manage Certificates**, then **+** and **Apple
   Development**. This makes the certificate that signs your apps.
2. **Find your team ID.** Run this in Terminal. The ID is the ten characters after `OU=`.

       security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject

3. **Save it in a private file.** Create `stacks/claude/ios/Config/Local.xcconfig` with this line,
   using your own ID. Git ignores the file, so the ID is never committed.

       DEVELOPMENT_TEAM = ABCDE12345

   Do this and leave the **Team** menu in Xcode's Signing tab alone. That menu writes your ID into
   the project file, which git does track.
4. **Connect the phone** to the Mac with a cable, unlock it and tap **Trust**.
5. **Turn on Developer Mode** on the phone: **Settings**, **Privacy & Security**, **Developer
   Mode**. The phone restarts. The switch only appears after the phone has been connected to Xcode.
6. **Run it.** In Xcode, pick your phone at the top of the window and press ▶.
7. If the phone says the developer is not trusted, open **Settings**, **General**, **VPN & Device
   Management**, tap your account and tap **Trust**. Then press ▶ again.
8. In the app, enter the Mac's Tailscale address, for example
   `https://studio.tail1234.ts.net:8443`, and tap **Save**. Then add the widgets as above.

If Xcode says it cannot register the bundle identifier, someone else already uses that name. Add a
line with a name of your own to `Local.xcconfig`:

    APP_BUNDLE_ID = com.yourname.claude-usage

**With a free Apple account the app stops opening after 7 days.** Connect the phone and press ▶
again to renew it. With the paid Apple Developer Program it lasts a year.

## What each size shows

| Size | Shows |
|---|---|
| Small | 5h and weekly gauges, today's and 7-day cost |
| Medium | every window's gauge with time to reset, today's and 7-day cost with request counts |
| Lock Screen circular | a ring for the window closest to its limit |
| Lock Screen rectangular | 5h and weekly percent, today's cost |
| Lock Screen inline | the window closest to its limit and today's cost |

Gauge colors follow the server's pace status: green for safe, yellow for on pace, orange for
aggressive, red for exhausted. "Today" is the server's day, in Eastern time.

## When the server does not answer

Each answer is saved on the phone. If a request fails, the widgets draw the saved reading and say
when it was read:

| Size | Sign of a saved reading |
|---|---|
| Small, medium | an orange `as of <time>` replaces the "updated" line |
| Lock Screen circular | a pause mark above the percentage and the time below it |
| Lock Screen rectangular | `as of <time>` on the last line; 5h and weekly share the first |
| Lock Screen inline | `as of <time>` after the percentage |

The rules are the Scriptable widget's:

- A reading from another day shows its date. Circular and inline then show only the date.
- Circular shows only usage, so it is marked only when the usage request failed. The other sizes
  are marked when either request failed, with the older time if both did.

Three things differ from the Scriptable widget:

- **Claude only.** There is no GPT reading, and so no provider name or C mark.
- **Inline never cuts the time.** iOS puts the date in front of this widget, which leaves little
  room. The widget drops the cost first, then shortens `as of` to `at` (`on` before a date), then
  drops the window's name.
- **With no saved reading there is no time at all.** Small and medium say "No reading yet" and
  leave the "updated" line out. The Lock Screen sizes show a dash.

The app shows the same reading and also the reason, for example "Server unreachable".

## Limits

- **iOS decides when a widget refreshes.** It is asked to after 15 minutes, but often takes up to
  an hour. Opening the app refreshes them at once.
- **The Mac must be awake and running claude's server, and Tailscale connected on the phone.**
  Otherwise you see the last reading.
- **Use an `https://` address on the phone.** iOS blocks plain `http://` to named servers. It
  allows `http://127.0.0.1`, which is why the Simulator works and the app needs no security
  exception (App Transport Security).

## Build and test from Terminal

Run these from the repository root. `pnpm verify` and CI do not build or test this app.

    xcodebuild test \
      -project stacks/claude/ios/ClaudeUsage.xcodeproj -scheme ClaudeUsage \
      -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
      -derivedDataPath stacks/claude/ios/build

That builds the app and the widgets, then runs the tests. To build only, replace `test` with
`build`. The app then is at
`stacks/claude/ios/build/Build/Products/Debug-iphonesimulator/ClaudeUsage.app`. To check that it
compiles for a real iPhone without signing it:

    xcodebuild build \
      -project stacks/claude/ios/ClaudeUsage.xcodeproj -scheme ClaudeUsage \
      -configuration Release -destination 'generic/platform=iOS' \
      -derivedDataPath stacks/claude/ios/build CODE_SIGNING_ALLOWED=NO

The app shares Notch's `NotchCore` code, so after changing that, run Notch's tests too:

    swift test --package-path stacks/claude/notch

To see the offline state without stopping your server, open the app once with the real address,
then save an address nothing listens on, such as `http://127.0.0.1:8799`.

## What is in this folder

| Folder | Holds |
|---|---|
| `App/` | the app's one screen |
| `Widget/` | the widgets and their layouts |
| `Shared/` | code both use: loading, saving, and the wording of each size |
| `Tests/` | tests of `Shared/`, against Notch's sample server answers |
| `Config/` | the app's ID, and the settings that let the app and widgets share saved data |

The server client, data models, cost sums, day keys and number formats come from
[`../notch/Sources/NotchCore`](../notch/Sources/NotchCore). A new Swift file in one of these
folders joins the project by itself.
