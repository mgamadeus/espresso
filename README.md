<img src="design/logo/espresso-1024.png" width="128" alt="">

# Espresso

A macOS menu bar app that keeps the Mac awake, **also while its displays are off**. macOS 14.4 or later, Apple silicon and Intel.

Apps that only keep the *display* on stop working the moment the display is switched off: the Mac falls asleep, VPNs drop,
long jobs stand still. Espresso asks macOS to keep the *Mac* awake and leaves the display out of it.

## Download

**[Download Espresso](https://github.com/mgamadeus/espresso/releases/latest/download/Espresso.zip)** (always the newest version)

Unpack it, move Espresso to Applications, open it. It is signed and checked by Apple. There is no automatic update.

## Use

A click on the cup opens the menu.

| In the menu bar | Means |
|---|---|
| full cup | awake without end |
| full cup and `1:59 h`, `30 min`, `42 s` | awake, time left |
| empty cup and – | paused: battery at 20 % or less |
| empty cup | off, the Mac may sleep |

- **Period:** without end, or 15 minutes to 12 hours.
- **Turn Off Now** and the **moon key** (Do Not Disturb, F6) switch the displays off; the Mac works on.
- **Never Turn Display Off Automatically** keeps the displays on as well.
- Closing the lid without an external display, *Sleep* in the Apple menu and an empty battery still put the Mac to sleep.

No permissions, no network access, no administrator rights. The interface is German or English, after the system's language.

## Build

`scripts/install-local.sh` builds, checks and installs into /Applications (needs Xcode).

For agents and contributors: [CLAUDE.md](CLAUDE.md), [docs/](docs/).
