# Contributing to Zwitch

Thanks for helping. Zwitch is small on purpose: one trigger key, one job.

**Contributions go through issues.** Bug reports, keyboard compatibility reports and feature
ideas are welcome. Pull requests from outside the project are not accepted: on this
repository only collaborators can open them. If you have a fix, describe it in an issue or
link to it in your fork, and the maintainer applies it (see [How to help](#how-to-help)).

The development notes below are for anyone who builds Zwitch: to prepare a fix in a fork, to
maintain a fork, or to understand the code.

## Development setup

You need macOS 14 or later and a current Xcode with a Swift 6 toolchain. CI builds on GitHub's
`macos-latest` image.

```bash
git clone https://github.com/okulov/zwitch.git
cd zwitch/app
swift build && swift test     # must pass before every commit
./scripts/run-local.sh        # build, sign, install to /Applications/Zwitch.app, launch
```

Create the self-signed **Zwitch Dev** code-signing certificate first, as described in
[README → Keep the Accessibility permission between rebuilds](README.md#keep-the-accessibility-permission-between-rebuilds).
Without it every rebuild gets an ad-hoc signature and macOS drops the Accessibility grant.

Note that `run-local.sh` replaces `/Applications/Zwitch.app`, and local builds use the same
bundle id as the release app.

## Architecture rule

The app is split into three SwiftPM modules (details in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)):

| Module | What goes there | Tests |
|--------|-----------------|-------|
| `ZwitchCore` | Pure logic with no system APIs: state, decisions, config, strings | Unit tests in `app/Tests/ZwitchCoreTests` |
| `ZwitchKit` | System glue: event tap, Text Input Source calls, HID remap, preferences, permissions | Live checks only |
| `Zwitch` | The menu-bar app: SwiftUI views, `AppController`, Sparkle wrapper | Live checks only |

- **Logic that doesn't need a system API goes into `ZwitchCore`, with tests.** If you find
  yourself writing an `if` about state in `ZwitchKit` or the UI, it probably belongs in Core.
- **`EngineState` is the single source of truth** for "should the engine run" and "what is
  blocking it". `Presentation` decides what the menu and Settings show, and `MenuBarIcon`
  picks the icon. Don't re-implement these decisions in the UI: change them in Core, where
  the tests catch regressions.
- Text Input Source (TIS) calls must run on the main thread. The event tap callback runs on
  its own thread and must stay cheap: classify the event, step the state machine, decide
  whether to suppress, nothing else.

## Tests

- `cd app && swift test` must pass. CI runs it on pushes to `main` and on pull requests.
- New Core logic comes with tests (Swift Testing: `@Suite`, `@Test`, `#expect`). Writing the
  test first is encouraged.
- A test must be able to fail: make fixtures differ from the expected result, so the test
  checks behavior and not an accidental match.

### What can't be tested automatically

The event tap, TIS, HID remap, permissions and Sparkle only work in a real login session, so
these need a person at a Mac. The maintainer checks the ones a change touches by hand before it
ships. If you propose a fix, say which of them you checked, on which macOS version and keyboard:

- Each trigger you touched: Fn / 🌐, Caps Lock, right ⌘. Tap switches exactly once; hold and
  key combinations (right ⌘ + C, Fn + arrow) don't switch.
- Manual correction starts off. Enable it and try double Shift on a word with trailing
  spaces and a selection in a native editor and a browser. Check both Shift keys, the
  resulting layout, undo, and that a single Shift, Shift-click, ordinary shortcuts,
  password fields and disabled switching leave the text alone.
- Caps Lock remap: applied while running with the Caps Lock trigger, removed on Disable, on a
  trigger change and on Quit; mappings for other keys kept; a Caps Lock mapping from another
  tool put back on removal (same boot session, Zwitch's pair still in place, no other Caps
  Lock mapping by then).
- Secure Input: record whether each trigger switches in a password field; with the Caps Lock
  trigger, Caps Lock works natively there within a few seconds; everything recovers after
  leaving the field.
- Sleep and wake: switching still works after the Mac wakes up.
- Keyboards: built-in, Apple Magic Keyboard, third-party keyboards (the Fn key in particular
  may not be visible to macOS on some of them; the Key tester in Settings shows this).
- Permissions and onboarding: a fresh grant of Accessibility, the Globe key set to and away
  from "Do Nothing" while Zwitch runs.
- Enable the layout indicator and open Settings. Switch between two apps that restore
  different layouts, both with Settings in the background and after closing it. Compare
  Zwitch with the macOS Input menu without clicking either icon.
- Check both icon styles with **Show extra Input menu commands** off and on. In each
  case, input sources should appear once at the top of the menu. Select another source
  and check that the checkmark moves. With extra commands on, use **Open Keyboard Settings…**
  to add or remove a source and confirm the menu updates without a restart.
- Keep Settings open and hide the menu bar icon. Remove the second layout in macOS.
  The status should warn about missing layouts and the icon should reappear. Restore
  the layout and verify the warning clears, the icon hides and switching resumes
  unless you disabled it manually.
- Disable switching with each icon style. The icon should dim, the menu should still open,
  and enabling switching again should restore full contrast.
- Check that the Settings switch follows the menu's Enable and Disable commands in both
  directions. With a single layout, **Set Up…** should replace the switch and take you to
  Input Sources. Restoring a second layout should bring the switch back.
- Change the trigger and interface language with Settings open. Confirm the menu and
  window show the new status and trigger immediately. Repeat with switching disabled
  and check that it stays disabled. Close and reopen Settings to check persistence.
- Leave the “You're up to date!” message open and use the menu to open Settings and check
  again. All commands should stay enabled and only one result window should remain. Repeat
  with a failed check.

## Reporting a bug

Open an issue with the bug report form. It asks for:

- macOS version (Apple menu → About This Mac)
- Zwitch version (shown next to the title in Zwitch Settings)
- trigger key (Fn / 🌐, Caps Lock or right ⌘)
- keyboard (built-in, Magic Keyboard, or the third-party model)
- the enabled layouts, in order
- what you did, what you expected and what happened; the status line from the Zwitch menu

Logs help with engine and remap problems:

```bash
log show --last 10m --predicate 'process == "Zwitch"'
```

Security issues: please don't open a public issue, see [SECURITY.md](SECURITY.md).

## How to help

Everything goes through issues:

- **Bugs and keyboard compatibility:** open an issue with the bug report form and the details
  listed in [Reporting a bug](#reporting-a-bug).
- **Feature ideas:** open an issue with the feature request form. Start with the problem you
  want solved; ideas that keep Zwitch to one key and one job have the best chance.
- **Fixes:** describe the fix in the issue, or push it to a branch in your fork and link the
  commit from the issue. Say why it's needed and which live checks you ran. The maintainer
  reviews it and applies the change in this repository.

## Change guidelines

The rules every change in this repository follows. They also apply to a fix you prepare in a
fork, so it can be applied as is:

- One focused change. No unrelated reformatting.
- `swift test` passes; new Core logic has tests.
- If behavior changes, update the docs (README, README.ru, docs/ARCHITECTURE.md) and add a
  line under `[Unreleased]` in [CHANGELOG.md](CHANGELOG.md).
- Don't bump `VERSION`; the maintainer does that when releasing.
- Website (`site/`): copy must describe only what the app actually does. Edit `site/index.html`
  and `site/install.html` (Russian text lives in their `data-ru` attributes) and regenerate the
  Russian pages with `python3 scripts/build-ru.py` (needs lxml 6.0.2, the CI pin); CI fails if
  `site/ru` is out of date. Never edit `site/ru/index.html` or `site/ru/install.html` by hand, and never edit
  `site/appcast.xml`: it is signed, and any change breaks updates for every installed copy.
  After editing `site/page.css`, run `python3 scripts/stamp-css.py --write`: it stamps the content pages
  with `/page.css?v=<hash>` so cached CSS is not served with new HTML; CI fails if the hashes are stale.
- Write code comments, docs and commit messages in English.

### Commit messages

English, imperative mood, with a short area prefix, as in the existing history:

```
app: switch on F18 key-down instead of release
site: fix Caps Lock gesture wording
docs: explain the HID remap cleanup
```

## Releases and signing

Release builds are signed with a Developer ID, notarized by Apple and published by the
maintainer. The signing certificate and the Sparkle EdDSA private key that signs the update
feed are not in this repository, and you don't need them: local builds use your own
"Zwitch Dev" certificate.

## License

By proposing a change, in an issue or from your fork, you agree that it is licensed under the
[MIT License](LICENSE).
