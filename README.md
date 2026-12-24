# Espresso

Menu bar app that keeps the Mac awake, **also while its displays are off**. Made because Lungo only holds
`PreventUserIdleDisplaySleep`: once the displays are switched off, the Mac falls asleep and the VPN drops (2026-12-24).

- Click: on or off. Right click: menu (period, display, moon key, battery pause, launch at login).
- Active = `PreventUserIdleSystemSleep`. "Keep Display On" adds `PreventUserIdleDisplaySleep`.
- The moon key (F6) switches the displays off: mapped to F18 like `hidutil` does, given back when the app ends.
- Limits: a closed lid without external display, "Sleep" in the Apple menu and an empty battery still put the Mac to sleep.

| | |
|---|---|
| `./install-app.sh [--login-item]` | build, self-test, sign, install into /Applications |
| `Espresso --self-test` | checks the switching against the system's own list |
| `ESPRESSO_DRY_RUN=1` | "displays off" is only logged |
| `~/Library/Logs/Espresso.log` | switching, displays, every sleep of the Mac |
| `pmset -g assertions` | what is held right now |

Logo: `design/logo/` — `Espresso.icon` (app icon), `menu-active.svg` and `menu-inactive.svg` (18×18 pt). Until they
exist the app uses a system symbol.
