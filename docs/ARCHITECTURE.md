# Zwitch architecture

This document is for contributors. It explains how Zwitch is put together and records the
platform behavior that shaped it: things you cannot see in the code but that cost real
debugging time to find out.

## Overview

Zwitch is a SwiftPM package in `app/` with three modules and one test target:

| Module | Role | Key types |
|--------|------|-----------|
| `ZwitchCore` | Pure logic, no system APIs. Everything here is unit-tested. | `EngineState`, `TriggerStateMachine`, `CapsTrigger`, `CapsLockRemap`, `LayoutCycler`, `GlobeFnUsage`, `Presentation`, `MenuBarIcon`, `Strings`, `ZwitchConfig` |
| `ZwitchKit` | System glue on top of Core. Checked live only. | `EventTapEngine`, `InputSourceSwitcher`, `SwitchController`, `KeyRemapper`, `GlobeKeyManager`, `Permissions`, `LaunchAtLogin`, `KeyTester`, `ConfigStore` |
| `Zwitch` | The menu-bar app (SwiftUI `MenuBarExtra`, `LSUIElement`). Checked live only. | `ZwitchApp`, `AppDelegate`, `AppController`, `SettingsView`, `OnboardingView`, `UpdaterService` |

Tests live in `app/Tests/ZwitchCoreTests` and use Swift Testing. Sparkle is the only external
dependency and is linked into the `Zwitch` target only.

The rule: if a piece of logic can be separated from a system API, it goes into `ZwitchCore`
with tests. `ZwitchKit` and the UI call Core for decisions and only perform the system calls.

## The path of a switch

```
key event ──▶ EventTapEngine (tap thread)
                 │ Fn / right ⌘: TriggerStateMachine (tap vs hold)
                 │ Caps Lock:    CapsTrigger (F18 key-down)
                 ▼ fire
              SwitchController.engineDidFire ──▶ hop to main thread
                 ▼
              InputSourceSwitcher.switchNext
                 │ LayoutCycler picks the layout after the current one
                 │ TISSelectInputSource
                 ▼ read back the current source and compare
              AppController (result, status)
```

## AppController: the coordinator

`AppController` (`@MainActor`, singleton `AppController.shared`) owns the engine, the remapper
and all UI state. It never decides on its own whether the engine should run; it builds an
`EngineInputs` snapshot and asks `EngineState`.

- **Polling.** Every 3 seconds `tick()` re-reads the Globe setting and Accessibility, recomputes
  health, starts or stops the engine according to `EngineState.shouldRun`, recreates the engine
  if the system disabled the tap for good, and syncs the Caps Lock remap. The menu-bar menu is
  native and doesn't redraw while open, so state is kept fresh in the background.
- **Reconcile.** Opening the menu, Settings or the setup window calls `reconcile()` for an
  immediate refresh. The controller also listens for `kTISNotifyEnabledKeyboardInputSourcesChanged`
  even when the icon is hidden. On the main thread it refreshes the picker if visible and
  runs `reconcile()` to update the layout list, status and interception.
- **Settings.** The controls edit the live configuration. Each change is saved immediately.
  Only a trigger change rebuilds the event tap, and switching stays off if the user disabled it.
  Login items use `SMAppService` and automatic update checks use Sparkle's own preferences.
  Closing Settings has no effect on saved values.
- **Settings header.** `Presentation.settingsControl(for:)` chooses the switch, a link to
  the relevant macOS settings or a retry button for a failed event tap. Secure Input
  leaves the switch available. The header draws a separate status dot while the menu
  includes its marker in the status text.
- **Wake.** On `NSWorkspace.didWakeNotification` the engine is recreated, because event taps
  often die across sleep.
- **Blockers.** With no Accessibility, fewer than two layouts, or the Fn trigger while the
  Globe key is occupied, the engine is not started at all, and if it is running it is stopped.
  Intercepting in those states would fight native switching and switch twice.
- **Windows.** Settings and the setup window are `NSWindow`s owned by the controller. The app is
  an `LSUIElement` (no Dock icon), which doesn't reliably bring a window to the front, so the
  activation policy is switched to `.regular` while a window (or a Sparkle window) is open and
  back to `.accessory` when all are closed.
- **Hidden icon.** `ZwitchConfig.showMenuBarIcon` hides the menu-bar icon. A problem state or a
  pending update shows it anyway (`Presentation.isMenuBarIconVisible`), and launching Zwitch
  again (`applicationShouldHandleReopen`) opens Settings.
- **Current input source.** Whenever the menu bar icon is visible, including for a problem
  or update, `AppController` observes the distributed `kTISNotifySelectedKeyboardInputSourceChanged`
  notification independently of the engine. AppKit suspends ordinary distributed notifications
  when Zwitch loses focus. Registering this observer with `.deliverImmediately` keeps the
  indicator current even when another app restores a layout after activation. Zwitch leaves
  the notification center's suspension state alone. It reads the selected source on the main thread
  on setup, after switches, on wake and during reconciliation. No polling or enumeration of
  layouts is needed for the indicator. `LayoutIndicator` derives a compact label from the ID
  and primary language. ASCII-capable sources use an outline, others a solid background.
  The menu shows the full localized name because variants can share a language code.
- **Disabled state.** Both icon styles use a half-opacity template for `.disabled`.
  `MenuBarExtra` extracts the underlying image, so the template itself carries the alpha.
  The button stays interactive and the source list retains full contrast.
- **Input menu.** The source picker always appears first, with either icon style.
  `AppController` lists enabled, selectable keyboard sources when the icon appears and refreshes them
  on `kTISNotifyEnabledKeyboardInputSourcesChanged`. Selection changes alone do not rebuild
  the list. The checkmark and selection use the source ID, so variants remain distinct.
  The menu includes input modes while the trigger still cycles through keyboard layouts.
  Hiding the icon removes the selection observer unless manual correction needs to remember
  a pair among three or more layouts. The optional `showInputMenu` setting defaults
  to off and adds two commands. One toggles the full name beside the icon
  (`showInputSourceName`), and the other opens the Input Sources editor directly.

## EngineState: single source of truth

`EngineState` (Core) answers three questions from `EngineInputs` (Accessibility, layout count,
trigger is Fn, Globe free, user enabled, engine running, tap disabled, Secure Input):

- `isBlocked`: no Accessibility, fewer than two layouts, or Fn with the Globe key occupied.
- `shouldRun`: the user hasn't disabled Zwitch and nothing blocks it.
- `health`: the status shown in the UI, in priority order: no Accessibility, needs layouts,
  Globe occupied, disabled, tap disabled, Secure Input, active.

`Presentation` maps health to the actions the menu and Settings show (both render from the same
struct), and `MenuBarIcon` maps it to an SF Symbol or a layout badge. The indicator keeps its
letters and adds an exclamation mark for a warning or a dot for an update.
Keep these decisions in Core so the tests cover both display styles.

## Threading

- **The event tap runs on its own thread** (`zwitch.eventtap`, QoS `userInteractive`) with its
  own run loop. The callback only classifies the event, steps the state machine and decides
  whether to suppress the event. There is no timer in the hot path: hold time is measured on
  release with a monotonic clock.
- **TIS calls run only on the main thread.** `TISSelectInputSource`,
  `TISCopyCurrentKeyboardInputSource` and `TISCreateInputSourceList` assert the main queue
  internally and crash elsewhere. `SwitchController.engineDidFire` is called on the tap thread
  and immediately hops to the main queue.
- `KeyRemapper` is called from the main thread only.
- Engine health changes are pushed through `onHealthChange` from any thread; `AppController`
  hops to the main actor before touching state.
- `start()` waits (with a cap) until the tap thread has published its run loop, and `stop()`
  waits for the thread to exit, so a stop or recreate can never leave an orphaned tap running
  next to a new one (which would switch twice).

## Event tap

`EventTapEngine` creates a session-level tap (`cgSessionEventTap`, head insert, filtering) for
`flagsChanged`, `keyDown` and `keyUp`.

- Accessibility (`AXIsProcessTrusted`) is required before the tap is created. If it is granted
  but `tapCreate` still fails (most likely Input Monitoring is missing), the engine doesn't
  start; `AppController` shows "tap disabled" because the engine isn't running, and tries again
  on every tick.
- When macOS disables the tap (`tapDisabledByTimeout` / `tapDisabledByUserInput`), the engine
  resets the state machine, re-enables the tap and checks that it actually came back. If not,
  health becomes "tap disabled" and `AppController` recreates the engine on the next tick.
- When a trigger fires, the triggering event is suppressed; with Caps Lock, every F18 key-down
  and key-up is. Everything else passes through untouched.

`KeyTester` is a separate, listen-only tap used by the key tester in Settings. It never
suppresses anything.

## Manual correction

The `correctWithDoubleShift` preference defaults to off. `DoubleShift` recognizes two
short taps on the same Shift key within 400 ms between releases. The existing event tap
passes Shift through. It does no text processing. The main actor checks the opt-in,
engine state and frontmost process, then uses TIS and `UCKeyTranslate` to build a
physical key map for the current and most recently used layout. The next enabled
layout is the fallback. Input methods without a keyboard layout are skipped.

`ManualCorrection` performs bounded Accessibility calls on a separate actor. It reads
the selection (up to 16,384 UTF-16 units) or a suffix of up to 256 units before the
caret. It checks focus, range and text before writing. Native controls normally use
`AXSelectedText`. Web editors can acknowledge writes without editing, so Zwitch sends
one Unicode replacement to the verified process after confirming its selection.
For controls without an `AXSelectedText` setter, this path requires both a writable
value and a writable selection range. Zwitch never writes the whole field value.

The native Discord composer reports success for range writes while leaving the caret
in place. When that composer lacks the selected-text setter and the selection is empty,
Zwitch directs Option-Shift-Left to Discord. It checks the selected text and range
against the expected word before sending any replacement. A different word boundary
cancels the edit. An existing selection skips the shortcut.

Only a verified replacement can change the input source. Secure Input and protected
fields are excluded. There is no typing buffer, clipboard fallback or text history.

Terminal views can expose a text role without an editable command line. With `ghbdtn`
typed at the prompt, Orca 1.4.315 exposed an empty xterm input field. In cmux 0.65.2
the terminal exposed the displayed text, but `AXSelectedTextRange` stayed at `{0, 0}`
and was read-only. Both cases leave the last-word lookup with an empty prefix.
The separate cmux TextBox exposes a writable range and supports correction in both
directions. Never infer the editable command from the last line of terminal output.

## Trigger state machine

`TriggerStateMachine` (Core) has three states: `idle`, `pending`, `disqualified`.

- Trigger down: `idle` → `pending`.
- Trigger up while `pending`: fire, back to `idle`.
- Any other key-down or key-up while `pending`, or a hold longer than 300 ms: `disqualified`.
  The next trigger up returns to `idle` without firing.
- Autorepeat of the trigger keeps `pending`; a trigger down while `disqualified` stays there.
- `reset()` is called on lifecycle boundaries (engine start, tap disabled) so a stray release
  after recovery can't fire.

Fn and right ⌘ come in as `flagsChanged`. The engine matches the physical key by key code (Fn 63,
right ⌘ 54) and tracks "held" with a per-key mask: `maskSecondaryFn` for Fn and the
device-dependent right-Command bit (`NX_DEVICERCMDKEYMASK`, `0x10`) for right ⌘, so holding the
left ⌘ doesn't hide the release of the right one. **Fn and right ⌘ switch on the release of a
short tap.**

**Caps Lock switches on the F18 key-down** and bypasses the state machine. `CapsTrigger`
(Core) fires on a non-autorepeat F18 (key code 79) key-down and suppresses both F18 key-down and
key-up. A real Caps Lock `flagsChanged` passes through, so if the remap isn't in place the system
keeps working normally.

## Caps Lock HID remap

Why: Caps Lock is a lock. Its `flagsChanged` event reports a change of the lock state, not a
press, so it arrives on press, on release, or not at all. The macOS option "Use the Caps Lock
key to switch to and from ABC" switches in parallel with Zwitch, and suppressing the event in a
session tap doesn't undo the lock state inside the keyboard driver. Remapping the key removes
all of that: F18 delivers clean key-down and key-up events.

How (`KeyRemapper` in Kit, `CapsLockRemap` in Core):

- The remap is a `UserKeyMapping` entry, Caps Lock (HID usage `0x700000039`) → F18
  (`0x70000006D`), set through `IOHIDEventSystemClient`: the same mechanism as
  `hidutil property --set`, no root needed. It doesn't survive a reboot.
- It is active only while the engine runs with the Caps Lock trigger and Secure Input is off
  (`CapsLockRemap.shouldBeActive`). Under Secure Input the tap can't see F18 and the system
  can't see Caps Lock, so the key would be dead; the remap is lifted within one 3-second tick.
- **Apply.** Read the existing mappings (if they can't be read, do nothing: fail closed). If an
  identical Caps Lock → F18 pair is already there and isn't ours, leave it and don't claim it.
  Otherwise save an ownership record first (JSON in `UserDefaults`: the boot session UUID from
  `kern.bootsessionuuid`, plus the first existing pair whose source key is Caps Lock, if
  there is one), then write the new list: every pair whose source key is Caps Lock is
  replaced by ours, and pairs for other source keys are kept as they are. The Caps Lock lock
  state is cleared at the same time, because once the key sends F18 there would be no way to
  turn a lit Caps Lock off.
- **Remove.** Only if there is an ownership record from the current boot session and our pair
  is still present; otherwise nothing is written and the record is deleted. Remove exactly our
  pair; put the recorded Caps Lock pair back only if no other pair for Caps Lock exists at
  that moment; delete the record. Pairs for other source keys are never touched, neither on
  apply nor on remove.
- **When it is removed.** On every engine stop, which includes Disable, a trigger change and
  every engine start (`startEngine()` begins with `stopEngine()`, so a leftover from a crash is
  cleaned up at launch even when the engine is blocked); on Quit (`applicationWillTerminate`);
  on `SIGTERM`, `SIGINT` and `SIGHUP`, which `AppDelegate` turns into a normal terminate.
  A crash or `SIGKILL` leaves the remap in place until the next launch or a reboot.

## Globe key

`GlobeKeyManager` reads `AppleFnUsageType` from the `com.apple.HIToolbox` preferences domain.
`0` means "Do Nothing" and the key is free for the Fn trigger; any other value is treated as
occupied without guessing what it does; a missing value is treated as not free.

- It calls `CFPreferencesAppSynchronize` before every read. A long-running process otherwise
  keeps serving a cached value, and the status wouldn't update after the user changes the
  setting in System Settings.
- **It never writes the setting.** See the hard-won facts below. To free the key, Zwitch opens
  System Settings → Keyboard and the user changes it there; the change applies immediately.

## Updates (Sparkle)

`UpdaterService` uses Sparkle 2's `SPUUpdater` with a subclass of `SPUStandardUserDriver`.

- **Signed feed.** The feed is `https://getzwitch.app/appcast.xml` (`site/appcast.xml` in this
  repository). `bundle.sh` writes `SUFeedURL`, `SUPublicEDKey` (from `app/Resources/SUPublicEDKey`),
  a daily `SUScheduledCheckInterval`, `SURequireSignedFeed` and `SUVerifyUpdateBeforeExtraction`
  into `Info.plist`. The last two go together: without `SURequireSignedFeed` Sparkle doesn't
  verify the feed signature at all, and `SURequireSignedFeed` without
  `SUVerifyUpdateBeforeExtraction` stops the updater from starting. `SUAllowsAutomaticUpdates`
  is off, so Sparkle never offers silent installation.
- Every installed copy applies this policy to its next update, so the policy can't be relaxed
  or fixed after the fact. Keep it intact.
- The feed is written and signed only by `scripts/appcast-add.py`; `scripts/check-appcast.py`,
  run by the site deploy script, refuses an unsigned feed or one whose latest DMG is missing. Editing `site/appcast.xml` by hand after signing
  breaks the signature, and every installed copy stops seeing updates.
- **Gentle reminders.** A scheduled check never opens a window: a menu-bar app would steal
  focus. `UpdaterService` reports the found version, `AppController.updatePending` is set, and
  the menu gets an "Update available" item; the menu-bar icon gets a badge unless a problem
  icon takes precedence. The Sparkle window opens only on a user action (Check for Updates…,
  Check Now / Install… in Settings, or that menu item).
- **Manual checks.** Sparkle's default alerts for “no update” and errors run an app-modal
  loop that disables all `MenuBarExtra` commands. `UpdateUserDriver` hands those messages to
  `AppController` for display in a standalone window and immediately acknowledges them.
  Sparkle can then close the progress window and finish the session. The result stays in
  Cmd+Tab until dismissed or replaced by a new check. Update offers and installation
  still use Sparkle's standard UI.
- **Packaging.** `bundle.sh` copies `Sparkle.framework` into `Contents/Frameworks`, deletes its
  `XPCServices` (only sandboxed apps need them), adds the `@executable_path/../Frameworks`
  rpath and signs from the inside out (Autoupdate, Updater.app, the framework, the app) with one
  identity and without `--deep`. The designated requirement stays the same across versions, so
  the Accessibility grant survives an update. An update that changed the bundle id or the
  signing identity would lose it.

## Localization

`Strings` (Core) is a hand-written English/Russian table. The language is chosen in Settings
(English, Russian, or System), independently of the macOS language, which is why it doesn't
use `.strings` files. Add new UI text to `Strings` in both languages; `StringsTests` covers the
strings with substituted values.

The website keeps Russian text in `data-ru` attributes of `site/index.html` and
`site/install.html`; `scripts/build-ru.py` generates `site/ru/index.html` and
`site/ru/install.html` from them. The other Russian pages in `site/ru/` are written by hand.

## Other pieces

- `LayoutCycler` (Core) picks the next layout from the list of enabled source IDs; if the
  current source isn't in the list, it starts from the first one.
- `InputSourceSwitcher` lists only enabled, selectable sources of type keyboard layout. Input
  modes of input methods (CJK) are excluded: they would enter the cycle, and the source that
  becomes current after selecting one may not match the requested ID.
- `LaunchAtLogin` uses `SMAppService.mainApp`, which works properly only for an app in
  `/Applications`.
- `ConfigStore` keeps `ZwitchConfig` as JSON in `UserDefaults`; decoding tolerates missing and
  old keys.

## Hard-won facts

These came from live testing. None of them can be derived from the code alone.

- **Writing the Globe setting from an app doesn't apply live.** Writing `AppleFnUsageType`
  with `CFPreferences`, even followed by `activateSettings -u`, is picked up only after the
  user logs out and back in. Zwitch would read its own write back as "free", start
  intercepting Fn, and the native Globe action would fire too: double switching. Only the user
  can free the key, in System Settings.
- **`CFPreferences` caches in a long-running process.** Call `CFPreferencesAppSynchronize`
  before reading `AppleFnUsageType`, or the status won't update after a change in System
  Settings.
- **Ad-hoc signing loses TCC grants on every build.** An ad-hoc designated requirement is the
  cdhash, which changes with every build, so Accessibility has to be granted again. A stable
  self-signed "Zwitch Dev" certificate gives a designated requirement of identifier plus
  certificate, which survives rebuilds.
- **TIS calls must be on the main thread**, or they crash in `dispatch_assert_queue`, most
  reliably while a window is open.
- **An invalid SF Symbol name makes the menu-bar icon invisible**: no error, the app just seems
  to do nothing. `MenuBarIcon` is in Core, and a test checks every symbol it can return.
- **Caps Lock can't be handled through `flagsChanged`.** See the HID remap section: state
  changes instead of presses, the parallel system Caps Lock switch, and a lock state that a
  suppressed event doesn't undo.
- **Don't intercept while blocked.** With no permission, fewer than two layouts or an occupied
  Globe key, the engine is stopped so native switching keeps working without a second switch on
  top.
- **Creating the tap is what puts the app into the Input Monitoring list.** Don't gate tap
  creation on an Input Monitoring check, or the app never appears there. For a `CGEventTap` the
  right APIs are `CGPreflightListenEventAccess` / `CGRequestListenEventAccess`, not
  `IOHIDRequestAccess` (that one is for `IOHIDManager`). With Accessibility granted, a session
  tap normally works without a separate Input Monitoring prompt.
- **Event taps often die after sleep.** The engine is recreated on wake, and a tap disabled for
  good is detected and recreated on the next tick.
- **Assigning `@Published` the same value still redraws.** The 3-second poll used to cost about
  0.8% CPU at idle because every assignment made SwiftUI rebuild the `MenuBarExtra` and redraw
  the icon. Polled fields are now assigned only when the value changes (`setIfChanged`).
- **Removing the menu-bar icon with ⌘-drag doesn't stick on recent macOS.** The icon
  disappears during the drag and comes back after release, so the `isInserted` setter path
  can't be exercised live. Hide the icon with the Settings toggle.
- **Updates keep the Accessibility grant** as long as the bundle id and the signing identity
  stay the same and nested code is signed inside out without `--deep`. This was confirmed with
  a live Sparkle update between two Developer ID builds. The hidden-icon setting and launch at
  login survive an update too.
- **Gatekeeper on macOS 15 and later:** "right-click → Open" no longer opens an app that isn't
  notarized. Testers of an ad-hoc or self-signed build have to use System Settings → Privacy &
  Security → Open Anyway.
- **No entitlements file is needed.** The event tap is gated at runtime by TCC
  (Accessibility), not by an entitlement; notarization only requires the hardened runtime,
  which `bundle.sh` enables when signing with a Developer ID. The app isn't sandboxed, which is
  also why it can't be on the Mac App Store.
