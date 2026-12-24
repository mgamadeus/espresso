import Foundation
import IOKit.pwr_mgt

@MainActor
enum SelfTest {
    /// The assertion types this process holds, as the system sees them.
    private static func held() -> Set<String> {
        var all: Unmanaged<CFDictionary>?
        IOPMCopyAssertionsByProcess(&all)
        let byProcess = all?.takeRetainedValue() as? [NSNumber: [[String: Any]]] ?? [:]
        return Set((byProcess[NSNumber(value: getpid())] ?? []).compactMap { $0[kIOPMAssertionTypeKey] as? String })
    }

    static func run() -> Never {
        Log.enabled = false
        let suite = "net.gerdan.Espresso.selftest"
        UserDefaults().removePersistentDomain(forName: suite)
        let defaults = UserDefaults(suiteName: suite)!
        var failures = 0
        func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name); if !ok { failures += 1 } }
        let system: Set = ["PreventUserIdleSystemSleep"], both: Set = ["PreventUserIdleSystemSleep", "PreventUserIdleDisplaySleep"]

        let keeper = AwakeKeeper(defaults: defaults)
        var source = PowerSource()
        keeper.power = { source }
        keeper.restore()
        check("first launch: active, only the Mac, not the display", held() == system)
        keeper.keepsDisplayOn = true
        check("display on as well", held() == both)
        keeper.deactivate()
        check("off: nothing held", held().isEmpty)
        keeper.toggle(); keeper.keepsDisplayOn = false
        check("toggled on again", held() == system && keeper.end == nil)
        source = PowerSource(onBattery: true, percent: 21); keeper.update()
        check("battery 21 %: awake", held() == system)
        source.percent = 20; keeper.update()
        check("battery 20 %: paused", held().isEmpty && keeper.isPausedByBattery)
        keeper.pausesOnLowBattery = false
        check("pause switched off: awake", held() == system)
        keeper.pausesOnLowBattery = true; source.onBattery = false; keeper.update()
        check("power adapter: awake again", held() == system && !keeper.isPausedByBattery)
        keeper.activate(until: Date().addingTimeInterval(1))
        check("period running", held() == system)
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        check("period over: off", held().isEmpty && !keeper.isActive)
        let second = AwakeKeeper(defaults: defaults); second.restore()
        check("next launch stays off", held().isEmpty)
        second.activate(minutes: 120)
        let third = AwakeKeeper(defaults: defaults); third.restore()
        check("next launch keeps the period", third.isActive && third.end == second.end && third.minutes == 120)
        third.activate(until: nil)
        check("without end replaces the period", third.end == nil && third.minutes == nil)
        third.deactivate(); second.deactivate()
        check("time left", [7200, 7199, 3600, 3541, 3540, 60, 59].map { Remaining.short($0) }
              == ["2:00 h", "2:00 h", "1:00 h", "1:00 h", "59 min", "1 min", "59 s"]
              && Remaining.exact(7199) == "1:59:59" && Remaining.exact(899) == "14:59")
        UserDefaults().removePersistentDomain(forName: suite)
        print(failures == 0 ? "all passed" : "\(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}
