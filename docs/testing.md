# Testing

| Check | How |
|---|---|
| rules, period, battery, stored state | `Espresso --self-test`; reads the system's own list; runs in every build |
| what is held now | `pmset -g assertions \| grep Espresso` |
| the menu | `ESPRESSO_DRY_RUN=1 <binary> --preview 4 [--minutes 120]` opens it for 4 s; end the installed app first. It opens on the active display. The bare binary has its own settings and shows "launch at login" as off |
| moon key without touching the displays | same start with `ESPRESSO_DRY_RUN=1`, send F18 (key code 0x4F) with a `CGEvent`, expect "displays off (dry run)" in the log |
| start at login | `/Applications/Espresso.app/Contents/MacOS/Espresso --login-item status` |
| did the Mac sleep? | `~/Library/Logs/Espresso.log` ("Mac goes to sleep (Espresso ACTIVE)"), and `pmset -g log \| grep "Entering Sleep"` |

The binary: `$(swift build -c release --show-bin-path)/Espresso`.

A screenshot of the menu alone: find the window of the process on layer 101 (`CGWindowListCopyWindowInfo`), then
`screencapture -x -o -l<id> file.png`. Do not take pictures of the whole screen; private files may be on it.

## Not checked yet

- A whole night with the displays off (first chance: the night to 2026-12-25; read the log).
- The battery pause on a real battery (self-test only) and the Intel half of the release on an Intel Mac.
