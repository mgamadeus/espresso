import Foundation

/// Decides whether the Mac is kept awake. Knows nothing about the menu.
@MainActor
final class AwakeKeeper {
    static let batteryLimit = 20

    private let defaults: UserDefaults
    private let system = PowerAssertion(.system)
    private let display = PowerAssertion(.display)
    private var timer: Timer?
    var onChange: () -> Void = {}
    /// Replaced in the self-test.
    var power: () -> PowerSource = PowerSource.current

    private(set) var isActive = false
    /// nil: without end.
    private(set) var end: Date?
    /// The chosen period; nil: without end.
    private(set) var minutes: Int?

    var keepsDisplayOn: Bool {
        get { defaults.bool(forKey: "keepsDisplayOn") }
        set { defaults.set(newValue, forKey: "keepsDisplayOn"); update() }
    }
    var pausesOnLowBattery: Bool {
        get { defaults.bool(forKey: "pausesOnLowBattery") }
        set { defaults.set(newValue, forKey: "pausesOnLowBattery"); update() }
    }

    var holdsSystem: Bool { system.isHeld }
    var holdsDisplay: Bool { display.isHeld }
    var isPausedByBattery: Bool { isActive && !system.isHeld }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: ["active": true, "keepsDisplayOn": false, "pausesOnLowBattery": true])
    }

    /// At launch: as it was left. A period that has run out meanwhile stays off.
    func restore() {
        guard defaults.bool(forKey: "active") else { return update() }
        if let saved = defaults.object(forKey: "end") as? Date {
            if saved > Date() { activate(until: saved, minutes: defaults.object(forKey: "minutes") as? Int) } else { deactivate() }
        } else { activate(until: nil) }
    }

    func activate(minutes: Int) {
        activate(until: Date().addingTimeInterval(Double(minutes) * 60), minutes: minutes)
    }

    func activate(until end: Date?, minutes: Int? = nil) {
        isActive = true
        self.end = end
        self.minutes = end == nil ? nil : minutes
        timer?.invalidate(); timer = nil
        if let end {
            let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.deactivate() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        save()
        Log.write("active, " + (end.map { "until \($0)" } ?? "without end"))
        update()
    }

    func deactivate() {
        isActive = false
        end = nil
        minutes = nil
        timer?.invalidate(); timer = nil
        save()
        Log.write("inactive")
        update()
    }

    func toggle() { isActive ? deactivate() : activate(until: nil) }

    /// Also called when the power source changes.
    func update() {
        if let end, end <= Date() { return deactivate() }
        let source = power()
        let allowed = !(pausesOnLowBattery && source.onBattery && source.percent <= Self.batteryLimit)
        let before = system.isHeld
        system.set(isActive && allowed)
        display.set(isActive && allowed && keepsDisplayOn)
        if isActive, before != system.isHeld { Log.write(system.isHeld ? "keeping awake" : "paused: battery \(source.percent) %") }
        onChange()
    }

    private func save() {
        defaults.set(isActive, forKey: "active")
        defaults.set(end, forKey: "end")
        defaults.set(minutes, forKey: "minutes")
    }
}
