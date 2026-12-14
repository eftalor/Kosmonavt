# Kosmonavt: notes for working on it

Design: `docs/superpowers/specs/2026-12-14-kosmonavt-design.md`. Plan: `docs/superpowers/plans/2026-12-14-kosmonavt.md`.
Background, requirements, and the hiccups that motivated it: `NOTES.md`.

## Build and test

- Swift Package Manager with the **Command Line Tools only** (no Xcode). Swift 5 mode plus StrictConcurrency;
  keep **zero warnings**. No SwiftUI macros (`@State`, `@Observable`): the macro plugin is missing.
- **XCTest and Swift Testing don't build** with only the Command Line Tools. Tests are the executable
  `core-checks` (plain `check`/`checkEqual`): `swift run core-checks` prints `N checks, M failures`, exits 1 on failure.
  Pure logic lives in `KosmonavtCore` so it can be checked there; the app target holds AX/AppKit code.
- `scripts/b.sh` is a quiet build wrapper (output in `.build-log`, prints errors/warnings and the tail).
- `./build.sh`: universal app, bundle id `local.kosmonavt`, `LSUIElement`, signed with the **"Kosmonavt Dev"**
  certificate. `--install` copies to `/Applications` (after `pkill -x Kosmonavt`).

## Signing (why it matters)

- Accessibility permission (TCC) is tied to the signature. Ad-hoc signatures change every build, so the permission
  would be lost on each rebuild. Hence a stable self-signed identity made by `scripts/make-cert.sh`.
- OpenSSL 3+/4 writes PKCS12 that `security import` rejects ("MAC verification failed"): the script uses
  `-keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1`.
- First use of the key gives `errSecInternalComponent` from a non-GUI shell until someone clicks **Always Allow**
  in the keychain dialog (run `codesign` once at the Mac).
- Other Macs: real distribution needs Developer ID signing and notarization (not done yet).

## Traps

- **Never toggle a running window manager's Accessibility permission**: quit it first. Doing it with Spaceman froze
  input on another Mac.
- On macOS 27 the permission pane is "Device Control and Data Access".
- Kosmonavt requires "Displays have separate Spaces" (`com.apple.spaces spans-displays` = 0).
- Log: `~/Library/Logs/Kosmonavt.log`.
