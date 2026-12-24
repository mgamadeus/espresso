import AppKit
import Carbon.HIToolbox
import IOKit.hid
import IOKit.hidsystem

/// Switches the displays off, from the menu or with the moon key (Do Not Disturb, F6).
@MainActor
final class DisplayOff {
    /// ESPRESSO_DRY_RUN=1: only log, the displays stay on.
    private let dryRun = ProcessInfo.processInfo.environment["ESPRESSO_DRY_RUN"] != nil
    private let key = MoonKey()
    private var lastWake = Date.distantPast
    private var ignorePress = false

    init() {
        key.onEvent = { [weak self] pressed in self?.keyEvent(pressed: pressed) }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.lastWake = Date()
                self?.key.refresh()
            }
        }
    }

    var usesMoonKey: Bool {
        get { key.isEnabled }
        set { key.isEnabled = newValue }
    }

    /// The pause lets the click or key end first; otherwise it would wake the displays again.
    func perform(after delay: TimeInterval = 0.6) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [dryRun] in
            Log.write(dryRun ? "displays off (dry run)" : "displays off")
            guard !dryRun else { return }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            process.arguments = ["displaysleepnow"]
            do { try process.run() } catch { Log.write("pmset failed: \(error.localizedDescription)") }
        }
    }

    private func keyEvent(pressed: Bool) {
        if pressed {
            // The press that wakes the displays must not switch them off again.
            ignorePress = CGDisplayIsAsleep(CGMainDisplayID()) != 0 || Date().timeIntervalSince(lastWake) < 2
        } else if !ignorePress {
            perform()
        }
    }
}

/// Maps the moon key to F18 (as `hidutil` does) and listens for F18. Needs no permission.
@MainActor
final class MoonKey {
    private static let moon: UInt64 = 0x1_0000_009B
    private static let f18: UInt64 = 0x7_0000_006D
    private static let source = "HIDKeyboardModifierMappingSrc", target = "HIDKeyboardModifierMappingDst"

    var onEvent: (Bool) -> Void = { _ in }
    private let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    private var hotKey: EventHotKeyRef?
    private var manager: IOHIDManager?

    var isEnabled = false {
        didSet {
            guard isEnabled != oldValue else { return }
            isEnabled ? enable() : disable()
        }
    }

    func refresh() { if isEnabled { map(true) } }

    private func enable() {
        installHandlerOnce()
        let status = RegisterEventHotKey(UInt32(kVK_F18), 0, EventHotKeyID(signature: 0x4553_5052, id: 1),
                                         GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr { Log.write("F18 not registered: \(status)") }
        map(true)
        watchKeyboards()
    }

    private func disable() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        map(false)
    }

    /// Changes only the entry of the moon key; other mappings stay.
    private func map(_ on: Bool) {
        var entries = (IOHIDEventSystemClientCopyProperty(client, "UserKeyMapping" as CFString) as? [[String: UInt64]]) ?? []
        entries.removeAll { $0[Self.source] == Self.moon }
        if on { entries.append([Self.source: Self.moon, Self.target: Self.f18]) }
        if !IOHIDEventSystemClientSetProperty(client, "UserKeyMapping" as CFString, entries as CFArray) {
            Log.write("key mapping failed")
        }
    }

    private var handlerInstalled = false
    private func installHandlerOnce() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var types = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return noErr }
            let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            MainActor.assumeIsolated { Unmanaged<MoonKey>.fromOpaque(context).takeUnretainedValue().onEvent(pressed) }
            return noErr
        }, 2, &types, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// A keyboard that connects later gets the mapping too. The devices are only watched, never opened.
    private func watchKeyboards() {
        guard manager == nil else { return }
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDPrimaryUsagePageKey: kHIDPage_GenericDesktop,
                                                kIOHIDPrimaryUsageKey: kHIDUsage_GD_Keyboard] as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, _ in
            guard let context else { return }
            let key = Unmanaged<MoonKey>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { key.refresh() }
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        self.manager = manager
    }
}
