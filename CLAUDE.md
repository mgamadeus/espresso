# Instructions for sessions in this repository

Espresso is a menu bar app (Swift, AppKit, no dependencies) that keeps the Mac awake, also while its displays are off.
It is the owner's own app, not a fork. This file and `docs/` hold everything a session needs; nothing else is assumed.

| Read | For |
|---|---|
| [docs/architecture.md](docs/architecture.md) | how it works, the files, the macOS facts it rests on |
| [docs/decisions.md](docs/decisions.md) | what the owner decided and why; do not reopen |
| [docs/testing.md](docs/testing.md) | self-test, looking at the menu, checking sleep, what is not checked yet |
| [docs/release.md](docs/release.md) | versions, signing, Apple's notary service, problems |
| [design/logo/README.md](design/logo/README.md) | app icon and menu bar mark, how they are computed |
| `CLAUDE.local.md` (not in Git) | the owner, this Mac, credentials by name, open points |

Skills in `.claude/skills/`: `build-install` (change, check, install on this Mac), `release` (notarised build).

## Layout

    Sources/Espresso/   the app
    support/            Info.plist template
    scripts/            build-app.sh, install-local.sh, release.sh
    design/logo/        Espresso.icon, menu-*.svg, and the scripts that draw them
    docs/               see above
    VERSION             the version, the only place it is written
    build/, .build/     results, ignored

## Rules

- **The core promise:** active means the Mac does not fall asleep from idleness, whatever the displays do. Every change to
  `PowerAssertion.swift` or `AwakeKeeper.swift` runs the self-test and gets a line there for new behaviour.
- **The mode is always visible:** in the menu in words; in the menu bar the cup is full (awake) or
  empty, with the time left only while a period runs (no sign for "without end").
- **Do not switch the owner's displays off for a test.** `ESPRESSO_DRY_RUN=1` only logs it.
- **One app at a time holds the moon key.** End the installed Espresso before starting a test copy, start it again after.
- End only processes you started or the installed Espresso, by PID; no broad `pkill`.
- No dependencies, no permissions, no network access, no `sudo` without the owner's word.
- Texts in the menu: German and English together, through `L(de, en)`. Files, comments and commits: English.
- Commit after each finished piece of work and keep the page it changes true in the same commit. Push after committing.
  Never force. The repository is public: what is pushed
  stays public. Publishing a release needs the owner's word each time.
- No personal data in tracked files; it belongs in `CLAUDE.local.md`.
