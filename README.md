# Zwitch

[![CI](https://github.com/okulov/zwitch/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/okulov/zwitch/actions/workflows/ci.yml?query=branch%3Amain)
[![Latest release](https://img.shields.io/github/v/release/okulov/zwitch)](https://github.com/okulov/zwitch/releases/latest)
[![License](https://img.shields.io/github/license/okulov/zwitch)](LICENSE)
![Platform: macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)

[Русская версия](README.ru.md)

Switch your Mac's keyboard layout with one key: Fn / 🌐, Caps Lock or right ⌘.

![Zwitch: instant layout switching for Mac](site/og.jpg)

Zwitch is a free menu-bar app for macOS. Tap the trigger key and Zwitch selects the next
keyboard layout itself, through the macOS Text Input Source API: no input-source switch
animation and no Caps Lock hold delay.

## Features

- **One trigger key, your choice:** Fn / 🌐 (Globe), Caps Lock or right ⌘. Fn is the default;
  change it in Settings.
- **Direct switching.** Zwitch selects the input source itself instead of going through the
  Globe key or the input menu. Measured on a built-in keyboard, a switch takes about 14 ms
  (p95, from key release until the new input source is active).
- **Uses the layouts you already have.** Zwitch cycles through the keyboard layouts enabled in
  macOS, in their order. Adding or removing a layout updates the status automatically,
  even with the icon hidden. Input methods such as Chinese or Japanese IMEs are not part
  of the cycle.
- **Tap, not hold** (Fn and right ⌘). A short tap switches. Holding the key for more than
  300 ms, or pressing another non-modifier key while holding it (right ⌘ + C, Fn + an arrow),
  does not switch, so the key still works as a modifier.
- **Caps Lock switches on press, once per press.** While Zwitch runs with this trigger, Caps
  Lock no longer types capitals (use Shift). When Zwitch is disabled or quit, Caps Lock works
  as before.
- **Steps aside when it can't work.** Without Accessibility access, with fewer than two
  layouts, or with the Fn trigger while the Globe key still has a system action, Zwitch
  intercepts nothing and native switching works as usual.
- **Status in the menu bar** and a setup window that shows what is missing and opens the right
  System Settings pane. The menu shows the trigger next to the status, for example **Active (Fn)**.
  The icon dims when you disable switching. The menu stays available.
- **Current layout in the menu bar.** In Settings, turn on **Show the current layout instead of
  the icon**. The indicator follows the active input source, including when another app
  restores a layout for the focused window.
- **Input sources.** The Zwitch menu always starts with your input sources. A checkmark
  marks the current source. Click another one to switch. Turn on **Show extra Input menu
  commands** in Settings to show the full name next to either icon or open Input Sources
  in System Settings, even if the macOS Input menu is hidden. Extra commands are off by default.
- **Fix a typing mistake.** Turn on **Double-tap Shift to fix the layout** in Settings.
  Tap the same Shift key twice to convert the selection or the last word before the
  cursor (e.g. `ghbdtn` → `привет`). Zwitch selects the matching layout. With three or
  more layouts it pairs the active one with the previous layout or, on first use, the next one.
  This requires a supported editable field and is off by default. Last-word correction
  doesn't work directly at the terminal prompt in Orca or cmux. In cmux, choose
  **View → Focus TextBox Input** before typing to use double Shift there.
- **Key tester** in Settings: shows whether macOS sees a key at all (useful for the Fn key on
  external keyboards).
- Launch at login, a menu-bar icon you can hide, English or Russian interface, update checks
  you can turn off.

Use the switch at the top of Settings to turn keyboard switching on or off. If setup
is incomplete, click **Set Up…** there to open the relevant macOS settings.
Changes take effect immediately. **Done** closes the window.

## Download

- [getzwitch.app](https://getzwitch.app) or [GitHub Releases](https://github.com/okulov/zwitch/releases).
- Notarized by Apple.
- macOS 14 (Sonoma) or later. Universal app: Apple Silicon (arm64) and Intel (x86_64).
- Free. Not on the Mac App Store: intercepting a key system-wide is not possible inside the
  App Store sandbox.

Step-by-step install guide: [getzwitch.app/install](https://getzwitch.app/install).

## First launch and permissions

1. Open the DMG, drag Zwitch to Applications and open it from there. On the one-time
   "downloaded from the Internet" prompt, click **Open**.
2. A setup window lists what is still needed and updates as you go:
   - **Accessibility** (System Settings → Privacy & Security → Accessibility). Zwitch needs it
     to see the trigger key. If Zwitch isn't in the list, click **+** and add it.
   - **The Globe key, for the Fn trigger** (the default). In System Settings → Keyboard, set
     **Press 🌐 key to** → **Do Nothing**. Zwitch can't change this setting for you: it only
     reads it and opens the Keyboard pane. Until it is set, Zwitch leaves Fn alone, so the
     key never switches twice.
   - **At least two keyboard layouts** enabled in macOS.
3. To use Caps Lock or right ⌘ instead, click the menu-bar icon → **Settings…** →
   **Trigger key**. Neither needs any macOS setting changed.

macOS may also list Zwitch under Privacy & Security → Input Monitoring, because creating a
keyboard event tap registers the app there. If Accessibility is granted but the menu keeps
showing "Tap disabled by system", check that Zwitch is turned on in that list too.

## How it works

- **Event tap.** A `CGEventTap` on its own thread watches key-down, key-up and modifier
  events. For Fn and right ⌘ a small state machine tells a tap from a hold; when it sees a
  tap, the release event is swallowed and a switch is requested.
- **Switching.** On the main thread, Zwitch picks the enabled keyboard layout after the
  current one, selects it with `TISSelectInputSource` and reads back which source is
  actually active.
- **Caps Lock.** Its key events report changes of the lock state, not presses: they can
  arrive on press, on release or not at all, and the macOS option to switch to ABC with Caps
  Lock fires alongside. So while Zwitch runs with the Caps Lock trigger, it remaps Caps Lock
  to F18 at the HID level (the `UserKeyMapping` property that `hidutil` also sets; no root
  needed) and switches on the F18 key-down. Zwitch removes the remap when you disable it,
  pick another trigger or quit, and when it is terminated normally (logout, `kill`).
  Mappings for other keys are kept. If another tool already maps Caps Lock, Zwitch replaces
  that mapping while it runs and puts it back when it removes its own, provided that, within
  the same boot session, Zwitch's mapping is still in place and Caps Lock has no other
  mapping by then. A crash or a force-kill (`kill -9`) leaves the remap in place until
  Zwitch starts again, which removes it, or until the Mac restarts.
- **Globe key.** Zwitch reads the "Press 🌐 key to" setting but never writes it: a value
  written by an app is not applied until you log out and back in, and in the meantime both
  macOS and Zwitch would switch on Fn.
- **Secure Input.** While Secure Input is on (for example in a password field), macOS stops
  passing key presses to event taps. The Caps Lock trigger can't fire then, so within a few
  seconds Zwitch lifts the remap and Caps Lock works natively until Secure Input ends. The
  menu shows the Secure Input state.
- **Updates** come through [Sparkle](https://sparkle-project.org) from a feed signed with an
  EdDSA key. The app rejects an unsigned or modified feed and checks the update's signature
  before unpacking it. A scheduled check never opens a window: a found update shows up as a
  badge on the menu-bar icon and an item in the menu. After a manual check, you can keep
  using the menu while the “You're up to date!” message or an error is on screen.

More detail for contributors: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Privacy

- No analytics, no telemetry, no crash reporting, no account.
- Zwitch recognizes key gestures without collecting a typing history. With manual correction
  enabled, a double Shift tap reads the selection or up to 256 UTF-16 units before the cursor
  through Accessibility. Processing stays in memory on your Mac. Zwitch skips secure fields,
  leaves the clipboard alone and never logs, saves or uploads the text.
- The only network traffic is the Sparkle update check: one request a day to
  `https://getzwitch.app/appcast.xml`, the same request when you click **Check for Updates…**
  or **Check Now**, and the download of an update you choose to install. Turn the daily check off in
  **Settings → Updates** ("Check for updates automatically"). Sparkle's optional system
  profile reporting is not enabled.
- Settings are stored locally, in the app's preferences (`UserDefaults`).

## Build from source

Requirements: macOS 14 or later and a current Xcode with a Swift 6 toolchain. CI builds on
GitHub's `macos-latest` image. Swift Package Manager fetches
[Sparkle](https://github.com/sparkle-project/Sparkle) on the first build.

```bash
git clone https://github.com/okulov/zwitch.git
cd zwitch/app
swift build && swift test     # build and run the unit tests
./scripts/run-local.sh        # build for this Mac's architecture, sign, install to /Applications, launch
./scripts/bundle.sh           # build app/build/Zwitch.app, universal (arm64 + x86_64) by default
```

- Test the event tap with the bundled app, not `swift run`: macOS ties the Accessibility
  permission to the bundle id and the code signature.
- `run-local.sh` quits a running Zwitch and replaces `/Applications/Zwitch.app`. Local builds
  use the same bundle id as the release app, so they share its settings and its Accessibility
  entry.
- `ARCHS="arm64" ./scripts/bundle.sh` builds a single architecture.

### Keep the Accessibility permission between rebuilds

macOS remembers the Accessibility grant by the app's code signature. An ad-hoc signature is
derived from the binary's hash, which changes on every build, so each rebuild looks like a new
app and the grant stops applying. Fix this once with a stable self-signed certificate named
**Zwitch Dev**, which `bundle.sh` (and therefore `run-local.sh`) picks up automatically:

1. Open **Keychain Access** with Spotlight (on macOS 15 and later it is no longer in the
   Utilities folder) and choose **Keychain Access → Certificate Assistant → Create a
   Certificate…** in the menu bar.
2. Name: `Zwitch Dev` (exactly). Identity Type: **Self Signed Root**. Certificate Type:
   **Code Signing**. Click **Create**; keep it in the login keychain.
3. Check: `security find-identity -p codesigning | grep "Zwitch Dev"`. The certificate is
   not trusted, so it doesn't show up with `-v`; that's fine for signing local builds.
4. Run `./scripts/run-local.sh`. Until you allow it, macOS asks whether `codesign` may use the
   new key, several times per build (once per signed part): enter your login password and
   click **Always Allow** each time.
5. Grant Accessibility once more (remove the old Zwitch entry first if there is one). After
   that, rebuilds keep the grant.

`bundle.sh` picks the signing identity in this order: `SIGN_IDENTITY` if set, a
"Developer ID Application" certificate if your keychain has one, "Zwitch Dev", then ad-hoc.
To force the dev certificate: `SIGN_IDENTITY="Zwitch Dev" ./scripts/bundle.sh`.

## Forks and redistribution

The MIT license lets you fork Zwitch and ship your own builds. If you do:

- **Please use a different name and icon** for redistributed builds, so users can tell them
  from the official app. The name appears in:
  - `APP_NAME` in `app/scripts/bundle.sh` and in `app/scripts/dmg.sh` (plus the fallback app
    path in `app/scripts/dmg-settings.py`);
  - the hardcoded `Zwitch.app` paths in `app/scripts/run-local.sh`;
  - `MenuBarExtra("Zwitch", …)` in `app/Sources/Zwitch/ZwitchApp.swift`;
  - the setup window title in `app/Sources/Zwitch/AppController.swift`;
  - the UI strings in `app/Sources/ZwitchCore/Strings.swift`.

  The icon is `app/Resources/Zwitch.icns`. The DMG background (`app/Resources/dmg-bg.png`,
  drawn by `app/scripts/render-dmg-bg.swift`) says "Install Zwitch" and shows getzwitch.app.
- **Change the bundle id:** `BUNDLE_ID` in `app/scripts/bundle.sh`. Otherwise your build shares
  settings and the Accessibility entry with the official app.
- **Use your own update feed and key:** change `SU_FEED_RELEASE` (written to `SUFeedURL`) in
  `app/scripts/bundle.sh` and replace `app/Resources/SUPublicEDKey` with the public key from
  your own Sparkle key pair (`generate_keys`, in `app/.build/artifacts/sparkle/Sparkle/bin/`
  after a build), so your build doesn't check this project's feed.
- The release scripts in `scripts/` and the website in `site/` are specific to getzwitch.app.

## Contributing

Issues are welcome: bug reports, keyboard compatibility reports and feature ideas. Pull
requests from outside the project are not accepted; if you have a fix, describe it in an issue
or link to it in your fork. Details: [CONTRIBUTING.md](CONTRIBUTING.md). Report security
issues privately, as described in [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE). Copyright (c) 2026 Vladimir Okulov.
