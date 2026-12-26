# Changelog

All notable changes to Zwitch. The version has a single source, the `VERSION` file
(bumped with `scripts/bump-version.sh`). Format: [Keep a Changelog](https://keepachangelog.com).

## [Unreleased]

## [0.5.2] - 2026-12-26
### Changed
- Updated the Sparkle updater from 2.10.1 to 2.11.1.

## [0.5.1] - 2026-12-24
### Fixed
- Double Shift now corrects the last word or selected text in Discord's native
  message composer. Zwitch checks the selection before replacing any text.

## [0.5.0] - 2026-12-20
### Added
- Turn on **Double-tap Shift to fix the layout** in Settings to correct the selected
  text or the last word before the cursor in supported native and web editors.
  Tap the same Shift key twice. Zwitch switches to the matching layout after the edit.
- With more than two layouts, correction uses the active layout and the previous one,
  falling back to the next enabled keyboard layout when needed.
- Correction runs locally on demand, skips protected fields and leaves the clipboard
  alone. The setting defaults to off for both new installs and upgrades.

## [0.4.0] - 2026-12-19
### Added
- The Zwitch menu now starts with a list of input sources. A checkmark shows which
  source is active. Click another source to switch.
- Enable **Show extra Input menu commands** in Settings to display the full source
  name in the menu bar and open Input Sources in System Settings.
- The menu bar icon dims when you turn off switching. You can still open the menu
  to select a source or turn switching back on.

### Changed
- Settings take effect immediately. **Done** closes the window.
- The menu and Settings show the trigger next to the status, for example **Active (Fn)**.
- The Settings header now puts the app icon, version, status and switch together.
  If a macOS setting blocks switching, **Set Up…** opens the relevant pane.
- Adding or removing a keyboard layout refreshes the status automatically, even with
  the icon hidden. Settings no longer needs a **Refresh status** button.

### Fixed
- The website fits narrow mobile screens without horizontal scrolling.

## [0.3.1] - 2026-12-18
### Fixed
- The menu-bar indicator now follows the active layout when switching between apps
  that use different input sources, including with Input Source Pro.
- The menu stays usable while a manual update check shows that Zwitch is up to date
  or reports an error.

## [0.3.0] - 2026-12-18
### Added
- Optional current keyboard layout indicator in place of the Zwitch menu-bar icon.
  The menu shows the full layout name, including when several layouts share a language.
- MIT license, public README (English and Russian), contributing guide, architecture notes,
  security policy, GitHub issue forms and CI.
- Site: a GitHub link in the footer of every page.

## [0.2.0] - 2026-12-13
### Added
- The app binary is universal (arm64 + x86_64): runs natively on Intel Macs.
- Automatic updates through Sparkle: a check once a day (can be turned off in Settings → Updates), with gentle reminders: a scheduled check doesn't open a window but shows a badge on the icon and a menu item.
- Settings → Updates shows a found update (the new and the installed version) and an "Install…" button.
- The menu-bar icon can be hidden in Settings. To bring it back, open Zwitch again: Settings opens, and you can turn the icon back on there. A problem (no permission, Globe key occupied, tap not working) or a pending update shows the icon automatically.
- Site: the privacy text mentions the daily update check on getzwitch.app.
- Onboarding window on first launch: step-by-step setup (Accessibility / freeing the
  Globe key / at least 2 layouts) with live status updates.
- Background state polling (3 s): the menu status and the engine are always up to date.
- Landing page `getzwitch.app`: SEO (JSON-LD SoftwareApplication + FAQPage, OG/Twitter, sitemap,
  robots) and GEO (`llms.txt`, AI crawlers), a comparison table, an honest install section.
- Single source of the version: the `VERSION` file + `scripts/bump-version.sh`.
- Styled DMG window: a background with a "Zwitch → Applications" arrow and an icon layout
  (`dmgbuild` + `render-dmg-bg.swift`, layout in `.DS_Store` without Finder/AppleScript).
- `site/install.html` page (`/install`): a step-by-step install guide (EN/RU) with mockups
  of the DMG window and the onboarding. The Download buttons on the home page start the download and open `/install`
  with a "Download started" banner; "Install guide →" links.

### Changed
- Freeing the Globe key only through System Settings (a programmatic write doesn't apply live).
- Install flow on the site for macOS 15+/26 (Privacy & Security → "Open Anyway").

### Fixed
- The Caps Lock trigger switched unpredictably (on hold, sometimes twice or not at all) because of a conflict with the system "Caps Lock → ABC" option and a wrong event model. Caps Lock is now remapped to F18 while Zwitch runs, and the layout switches exactly once per press.
- Invisible menu-bar icon (invalid SF Symbol) + a regression test for the symbols.
- Leaked reference to the onboarding window when it was closed with the close button.
- Stale reads of `AppleFnUsageType` (added `CFPreferencesAppSynchronize`).
- Idle CPU ~0.8% → ~0.02%: background polling reassigned `@Published` properties with the same
  values, and SwiftUI redrew the menu-bar icon every 3 s. Values are now assigned only when they
  change; `lastSwitch` is no longer `@Published` (it caused a redraw on every switch).

## [0.1.0] - 2026-06-26
### Added
- First build: instant layout switching on a trigger key (Fn / 🌐, Caps Lock,
  right ⌘) through `TISSelectInputSource`, menu-bar UI, Settings, key tester.
- Feasibility prototype: a preliminary go on the built-in keyboard with Globe set to
  Do Nothing (latency p95 about 12–17 ms, no double switching).
