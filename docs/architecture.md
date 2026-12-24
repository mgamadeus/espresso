# How Espresso works

## The macOS facts

macOS keeps a list of reasons not to sleep, "power assertions" (`pmset -g assertions`); the system service `powerd` reads
it before an idle Mac goes to sleep.

| Assertion | Effect | Displays switched off |
|---|---|---|
| `PreventUserIdleDisplaySleep` | displays do not turn off by themselves; the lit display keeps the Mac awake | the Mac falls asleep |
| `PreventUserIdleSystemSleep` | the Mac does not sleep from idleness | **still holds** |

Seen in the power log on 2026-12-24: with only the first one held, the Mac slept 2 to 160 minutes after
`pmset displaysleepnow`, as soon as no other program held a reason. While asleep it woke for seconds to minutes ("DarkWake"),
too short for a VPN.

An assertion ends with its process, so a crash never leaves the Mac awake. It does not stop a closed lid (without external
display), *Sleep* in the Apple menu or an empty battery. Working with a closed lid would need `pmset disablesleep` as root;
left out on purpose.

## The files (`Sources/Espresso`)

| File | |
|---|---|
| `PowerAssertion.swift` | one entry in that list; `PowerSource` (battery or adapter, percent); `Log` |
| `AwakeKeeper.swift` | the rules: active or not, period, battery pause, what is stored. Knows no menu; tested by itself |
| `DisplayOff.swift` | `pmset displaysleepnow`; `MoonKey` |
| `StatusMenu.swift` | status item, menu, time left (`Remaining`), log of sleep and waking |
| `SelfTest.swift` | `--self-test` |
| `main.swift` | command line options, start, orderly end on SIGTERM |

## The moon key

The key sends usage 0x9B on page 0x01 (Do Not Disturb). `MoonKey` maps it to F18 with the `UserKeyMapping` property, as
`hidutil` does, and registers F18 as a hot key. Neither needs a permission. Only the moon key's own entry is changed; it is
removed when the switch goes off or the app ends (`kill -9` leaves it until the next start or restart of the Mac). It is set
again when a keyboard connects and when the displays wake.

The displays go off 0.6 s after the key is **released**, else the release would wake them. A press that wakes the displays
does not switch them off again.

## Stored settings (`defaults read net.gerdan.Espresso`)

`active`, `end`, `minutes`, `keepsDisplayOn`, `pausesOnLowBattery`, `moonKey`. At start the last state returns; a period
that ran out meanwhile stays off. Start at login is held by macOS (`SMAppService`), not by the app.
