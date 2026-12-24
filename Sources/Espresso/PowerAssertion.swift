import Foundation
import IOKit.ps
import IOKit.pwr_mgt

/// One entry in the system's list of reasons to stay awake (`pmset -g assertions`).
final class PowerAssertion {
    enum Kind {
        /// The Mac stays awake, whether its displays are on or off.
        case system
        /// The displays stay on. On its own this is NOT enough: once the displays are off, it no longer keeps the Mac awake.
        case display
    }

    private let kind: Kind
    private var id = IOPMAssertionID(0)
    var isHeld: Bool { id != 0 }

    init(_ kind: Kind) { self.kind = kind }
    deinit { set(false) }

    func set(_ on: Bool) {
        guard on != isHeld else { return }
        if on {
            let type = kind == .system ? kIOPMAssertionTypePreventUserIdleSystemSleep : kIOPMAssertionTypePreventUserIdleDisplaySleep
            let name = kind == .system ? "Espresso: Mac bleibt wach" : "Espresso: Bildschirm bleibt an"
            let result = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), name as CFString, &id)
            if result != kIOReturnSuccess { id = 0; Log.write("assertion \(kind) failed: \(result)") }
        } else {
            IOPMAssertionRelease(id)
            id = 0
        }
    }
}

struct PowerSource: Equatable {
    var onBattery = false
    var percent = 100

    static func current() -> PowerSource {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        var state = PowerSource()
        state.onBattery = (IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?) == kIOPSBatteryPowerValue
        for source in IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef] {
            guard let values = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  values[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = values[kIOPSCurrentCapacityKey] as? Int, let full = values[kIOPSMaxCapacityKey] as? Int, full > 0
            else { continue }
            state.percent = now * 100 / full
        }
        return state
    }
}

/// ~/Library/Logs/Espresso.log: switching, displays, and every sleep of the Mac.
enum Log {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Espresso.log")
    static var enabled = true
    private static let stamp: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; return f
    }()

    static func write(_ text: String) {
        guard enabled else { return }
        let line = Data("\(stamp.string(from: Date())) \(text)\n".utf8)
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 1_000_000 {
            try? FileManager.default.removeItem(at: url)
        }
        if let file = try? FileHandle(forWritingTo: url) {
            _ = try? file.seekToEnd(); try? file.write(contentsOf: line); try? file.close()
        } else { try? line.write(to: url) }
    }
}
