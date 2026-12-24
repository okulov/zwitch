# Security policy

## Reporting a vulnerability

Please report vulnerabilities privately through GitHub private vulnerability reporting: open
the repository's **Security** tab and click **Report a vulnerability**. Don't open a public
issue or discussion for a security problem.

Include what you found, the affected version, the macOS version, and steps or a proof of
concept to reproduce it. Please give the maintainer reasonable time to ship a fix before
disclosing the issue publicly.

## Supported versions

Only the latest release gets security fixes. Fixes ship as a new release, delivered through
the app's update check and on [getzwitch.app](https://getzwitch.app).

## Scope

Zwitch runs with Accessibility access and, with the Caps Lock trigger, sets the system HID key
mapping (`UserKeyMapping`), so these areas matter most:

- **Event tap.** While Zwitch runs, its `CGEventTap` sees key events system-wide. Anything that
  makes Zwitch record, log, expose or transmit keystrokes, suppress other keys or inject
  unintended events is in scope.
- **Manual correction.** Only an explicit double Shift gesture with correction enabled
  should access text. Reading protected input, editing the wrong field, leaking text, or
  directing a selection shortcut or Unicode replacement to another process is in scope.
- **HID remap.** With the Caps Lock trigger, Zwitch writes the `UserKeyMapping` property
  (Caps Lock → F18). Ways to make it drop mappings for other keys, fail to put back a Caps
  Lock mapping it replaced when the documented conditions hold (same boot session, its own
  pair still in place, no other Caps Lock mapping by then; see
  [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md#caps-lock-hid-remap)), leave the remap in place
  after a normal quit, or abuse the ownership record it keeps in its preferences are in scope.
- **Update feed signing.** Updates are installed only from a feed signed with the project's
  EdDSA key (`SURequireSignedFeed`, `SUVerifyUpdateBeforeExtraction`). Any way to get an
  installed copy to accept an unsigned or tampered feed, an update not signed with that key, or
  to otherwise bypass Sparkle's checks is in scope.

Out of scope:

- Attacks that need root or an already compromised user account.
- Vulnerabilities in macOS or in Sparkle itself (please report those upstream; do tell us if
  Zwitch's configuration makes them exploitable).
- Builds you made yourself, which are not notarized and are signed with your own certificate.
- A remap left in place after a crash or a force-kill (`kill -9`): this is documented
  behavior, and the next launch of Zwitch removes it.
