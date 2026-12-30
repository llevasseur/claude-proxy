# Claude Usage for iPhone and Apple Watch

A small iPhone app, its widgets and a Control Center button, and an
[Apple Watch app](#the-apple-watch-app) with a Smart Stack widget. They show what
[Claude Notch](../notch/README.md) shows for Claude: the 5-hour, weekly and Fable fuel gauges, plus
today's and the last seven days' cost, which the watch leaves out. As in Notch, every percentage is what you have **left**. The
app is where you set the server's address and see the current reading. The rest comes with it.

It reads `GET /api/usage` and `GET /api/trends?days=7` from claude's server and changes nothing
there.

You need a Mac with Xcode. It was built with Xcode 27.3 and tried in the iOS 27.3 Simulator. It
is set to accept iOS 17 or newer, but no older version has been tried. The Control Center button
needs iOS 18. An earlier version, with bars instead of dials, was installed on a real iPhone. The
dials and the button have only been tried in the Simulator.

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
- **Control Center:** see [below](#the-control-center-button).

## Put it on your iPhone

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

### Update it later

1. On the Mac, get the new code: `git checkout main`, then `git pull`.
2. Connect the phone and unlock it.
3. Open `ClaudeUsage.xcodeproj` in Xcode, pick your phone at the top and press ▶.

The new version replaces the old one and keeps the address, the saved reading and your widgets.

## What each size shows

| Size | Shows |
|---|---|
| App | every window's dial, percent left, pace in words and time to reset; both costs |
| Small | 5h and weekly dials with percent left and time to reset, today's and 7-day cost |
| Medium | the same for every window, and the costs with request counts |
| Lock Screen circular | a mini gauge and percent left for the window closest to its limit |
| Lock Screen rectangular | 5h and weekly percent left, today's cost |
| Lock Screen inline | percent left for the window closest to its limit, and today's cost |
| Control Center button | a small dial and percent left for the 5-hour window, and when it was read |

How to read a dial:

- The needle runs from F, all of the allowance left, to E, none left. Under 10% the percentage
  gets a decimal.
- The fuel pump lights up at 10% left or less.
- The short dotted mark is where the needle will be at the reset if you keep up this pace.
- The colors are Notch's, darker on a light background: green for safe, teal for on pace, amber
  for aggressive, red for exhausted. iOS draws the Lock Screen and Control Center in one color.

"Closest to its limit" means the worst pace first, then the least left, as in Notch. "Today" is
the server's day, in Eastern time.

In the app the needles sweep up from E each time you open it. With **Reduce Motion** on (iPhone
**Settings**, **Accessibility**, **Motion**) they do not move. Widgets never animate them.

## The Control Center button

To add it (iOS 18 or newer):

1. Swipe down from the top right corner to open Control Center.
2. Tap **+** in the top left corner, then **Add a Control** at the bottom.
3. Find **Claude Usage**, or search for it, and tap its dial.
4. **Make it wider: drag the handle at its bottom right corner to the right.** The smallest size
   shows only the dial, with no percentage. iOS allows no text there.
5. Tap an empty spot to finish.

iOS also offers the button for the two bottom corners of the Lock Screen and, on iPhones that have
one, the Action button. Expect only the dial there. It still opens the app. Neither place has
been tried.

It reads, for example, `5h 67% left` with `Dec 30 14:58` under it. Tapping it opens the app.

**It always shows the 5-hour limit**, even when the weekly one is closer to running out. If the
server sends no 5-hour window, it says "No 5h reading" and shows no number.

**The needle moves in steps of 10%,** from F on the left to E on the right, so at 4% it already
points at E. The exact percentage is in the text. **A dial with no needle means the number is not
current:** the server did not answer, or there is no reading. A percentage beside it is the saved
one, from the time on the second line.

**The second line is when the number was read, and it is always there.** iOS does not ask for a new
number when you open Control Center. The app asks when you open it, and so do the widgets when iOS
refreshes them, so the button, needle included, can lag behind. With no saved reading it says
"No reading yet".

## The Apple Watch app

It shows three of Notch's dials: 5-hour, weekly and Fable, each with its percent left. There is an
app and a widget for the Smart Stack, the list of widgets under the watch face. The watch face
itself needs no change. It needs watchOS 26 or newer.

**It has only been tried in the watchOS 27.3 Simulator, on 40 mm and 46 mm watches.** It has not
been on a real watch or on watchOS 26. The iPhone sending readings to the watch has not been tried
at all, because the iOS 27.3 Simulator is missing the part of iOS that does it.

### Put it on your watch

The watch app is inside the iPhone app, so the steps in
["Put it on your iPhone"](#put-it-on-your-iphone) install both. Keep the watch near the iPhone, on
your wrist or charger, and unlocked.

1. **Turn on Developer Mode on the watch:** **Settings**, **Privacy & Security**, **Developer
   Mode**. The watch restarts. The switch appears once the iPhone has been connected to Xcode with
   the watch nearby.
2. **Run the iPhone app** from Xcode with the **ClaudeUsage** scheme and your iPhone selected.
3. **If the app is not on the watch after a few minutes,** open the **Watch** app on the iPhone,
   scroll to **Available Apps** and tap **Install** beside Claude Usage. If that fails, pick the
   **ClaudeUsageWatch** scheme and your watch at the top of Xcode and press ▶.
4. **Open the iPhone app once** with the server's address saved. That sends the address to the watch.
5. **Open Claude Usage on the watch.**

To add the widget, turn the Digital Crown up from the watch face, scroll to **Edit** at the bottom
and tap it. Tap **+**, pick **Claude Usage**, tap the widget, then tap the check mark. If there is
no **Edit** button, hold down on a widget instead. Tapping the widget opens the app.

### Where the number comes from

The watch asks the Mac first, at the address saved in the iPhone app. If the Mac does not answer
within 8 seconds, the watch asks the iPhone to read the server and shows what the iPhone sends. The
last line of the watch app says which one you are looking at:

| Last line | Meaning |
|---|---|
| Direct from your Mac | the watch reached the Mac by itself |
| Sent by your iPhone | the watch could not reach the Mac, and this is the iPhone's reading |
| Saved, from your Mac | neither answered, and this is the watch's own last reading |
| Open the iPhone app | the iPhone has not sent an address yet |

Nobody has checked whether a watch can reach the Mac through Tailscale on the iPhone. If you only
ever see "Sent by your iPhone", it cannot.

### How old the number can be

The time under the dials is when the Mac was read. The widget shows it for an old reading and for
any reading from the iPhone.

- **The app** reads again every time you open it or raise your wrist to it.
- **The widget** asks watchOS for a new reading every 15 minutes. watchOS decides, and an hour or
  more is normal. The widget can only ask the Mac. It cannot ask the iPhone.
- **The iPhone** sends a reading when you open the iPhone app, when the watch app asks, and when
  iOS runs the app in the background. The app asks for that every 15 minutes, but iOS may take
  hours, or never do it if you rarely open the app or swipe it closed.

So if the direct route does not work, the widget can be hours behind. Opening the watch app updates
it. Opening the iPhone app only sends a reading, which watchOS hands over when it chooses.

**A dial with no needle and no color means the number is old.** That happens when:

- a direct reading is an hour old, or the next request to the Mac failed and the iPhone has sent
  nothing newer
- an iPhone reading is 15 minutes old, or the iPhone's own request to the Mac failed
- you open the app and nothing has answered yet

An orange `as of <time>` says when it was read, with the date if that was another day. With nothing
saved there is no number and no time. If the server sends no 5-hour window, the big dial says
"No 5h reading" and the other two still work.

## When the server does not answer

This is about the iPhone. The watch's rules are [above](#how-old-the-number-can-be).

Each answer is saved on the phone. If a request fails, the widgets draw the saved reading and say
when it was read:

| Size | Sign of a saved reading |
|---|---|
| Small, medium | an orange `as of <time>` replaces the "updated" line |
| Lock Screen circular | a pause mark beside the percentage and the time below it |
| Lock Screen rectangular | `as of <time>` on the last line; 5h and weekly share the first |
| Lock Screen inline | `as of <time>` after the percentage |
| Control Center button | the dial has no needle; the date and time it was read is there, as always |

The rules are the Scriptable widget's:

- A reading from another day shows its date. Circular and inline then show only the date.
- Circular shows only usage, so it is marked only when the usage request failed. The other sizes
  are marked when either request failed, with the older time if both did.

These things differ from the Scriptable widget:

- **Percent left, not percent used.** 5% here is nearly empty. 5% there is nearly full.
- **Dials instead of bars and a ring**, and there is no Control Center button there.
- **Claude only.** There is no GPT reading, and so no provider name or C mark.
- **Inline never cuts the time.** iOS puts the date in front of this widget, which leaves little
  room. The widget drops the cost first, then shortens `as of` to `at` (`on` before a date), then
  drops the window's name, then the word `left`.
- **With no saved reading there is no time at all.** Small and medium say "No reading yet" and
  leave the "updated" line out. The Lock Screen sizes show a dash.

The app shows the same reading, with its time and the reason (for example "Server unreachable")
above the dials.

## Limits

- **iOS decides when a widget refreshes.** It is asked to after 15 minutes, but often takes up to
  an hour. Opening the app refreshes them at once.
- **The Mac must be awake and running claude's server, and Tailscale connected on the phone.**
  Otherwise you see the last reading.
- **Use an `https://` address on the phone.** iOS and watchOS block plain `http://` to named
  servers. They allow `http://127.0.0.1`, which is why the Simulator works and the app needs no security
  exception (App Transport Security).

## Build and test from Terminal

Run these from the repository root. `pnpm verify` and CI do not build or test these apps.

    xcodebuild test \
      -project stacks/claude/ios/ClaudeUsage.xcodeproj -scheme ClaudeUsage \
      -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
      -derivedDataPath stacks/claude/ios/build

That builds the iPhone app with the watch app inside it, then runs the iPhone tests. To build only, replace `test` with
`build`. The app then is at
`stacks/claude/ios/build/Build/Products/Debug-iphonesimulator/ClaudeUsage.app`. To check that it
compiles for a real iPhone without signing it:

    xcodebuild build \
      -project stacks/claude/ios/ClaudeUsage.xcodeproj -scheme ClaudeUsage \
      -configuration Release -destination 'generic/platform=iOS' \
      -derivedDataPath stacks/claude/ios/build CODE_SIGNING_ALLOWED=NO

The watch app is then in `ClaudeUsage.app/Watch/` under
`stacks/claude/ios/build/Build/Products/Release-iphoneos/`. To run the watch's own tests:

    xcodebuild test \
      -project stacks/claude/ios/ClaudeUsage.xcodeproj -scheme ClaudeUsageWatch \
      -destination 'platform=watchOS Simulator,name=Apple Watch SE 3 (40mm)' \
      -derivedDataPath stacks/claude/ios/build

The apps share Notch's `NotchCore` code, so after changing that, run Notch's tests too:

    swift test --package-path stacks/claude/notch

To see the offline state without stopping your server, open the app once with the real address,
then save an address nothing listens on, such as `http://127.0.0.1:8799`.

## Change the button's dial

iOS draws only symbol images in a Control Center button, so its dial is 12 of them: one for each
10%, and one with no needle. A script draws them into `Shared/Dial.xcassets`. To change how they
look, edit the script and run it from the repository root:

    node stacks/claude/ios/scripts/make-dial-symbols.mjs

Then look at the button in Control Center. A symbol iOS cannot use there can still build, pass the
tests and show up blank.

## What is in this folder

| Folder | Holds |
|---|---|
| `App/` | the app's one screen |
| `Widget/` | the widgets, their layouts and the Control Center button |
| `Watch/` | the watch app: its screen, and the order it asks for a reading in |
| `WatchWidget/` | the Smart Stack widget |
| `Shared/` | code the iPhone app and widgets use: loading, saving, wording, and what goes to the watch |
| `WatchShared/` | code the watch app and its widget use: choosing the reading, its wording, the dial |
| `Tests/` | tests of `Shared/`, against Notch's sample server answers |
| `WatchTests/` | tests of `WatchShared/`, against the same answers |
| `scripts/` | the script that draws the button's dial |
| `Config/` | the app's ID, and the settings that let each app share saved data with its widgets |

The dials, percent-left sums, server client, data models, cost sums, day keys and number formats
come from [`../notch/Sources/NotchCore`](../notch/Sources/NotchCore). A new Swift file in one of
these folders joins the project by itself. One in `Shared/` joins the watch app too, so leave it out
of the three watch targets in Xcode if it uses something only iOS has.
