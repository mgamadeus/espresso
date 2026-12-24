import AppKit
import IOKit.ps
import ServiceManagement

func L(_ de: String, _ en: String) -> String {
    (Locale.preferredLanguages.first ?? "en").hasPrefix("de") ? de : en
}

@MainActor
final class StatusMenuController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let keeper = AwakeKeeper()
    private let displayOff = DisplayOff()
    private let menu = NSMenu()
    private var statusItem: NSStatusItem!
    private var sleptAt: Date?

    private static let durations: [(minutes: Int, de: String, en: String)] = [
        (15, "15 Minuten", "15 Minutes"), (30, "30 Minuten", "30 Minutes"), (60, "1 Stunde", "1 Hour"),
        (120, "2 Stunden", "2 Hours"), (240, "4 Stunden", "4 Hours"), (480, "8 Stunden", "8 Hours"),
        (720, "12 Stunden", "12 Hours")]

    private lazy var activeView = SwitchItemView(title: L("Mac wach halten", "Keep Mac Awake")) { [weak self] on in
        on ? self?.keeper.activate(until: nil) : self?.keeper.deactivate()
    }
    private lazy var displayView = SwitchItemView(title: L("Bildschirm anlassen", "Keep Display On")) { [weak self] in
        self?.keeper.keepsDisplayOn = $0
    }
    private lazy var moonView = SwitchItemView(title: L("Mond-Taste (F6) schaltet Bildschirm aus", "Moon Key (F6) Turns Display Off")) { [weak self] in
        UserDefaults.standard.set($0, forKey: "moonKey")
        self?.displayOff.usesMoonKey = $0
    }
    private lazy var batteryView = SwitchItemView(title: L("Pause ab \(AwakeKeeper.batteryLimit) % Akku", "Pause at \(AwakeKeeper.batteryLimit)% Battery")) { [weak self] in
        self?.keeper.pausesOnLowBattery = $0
    }
    private lazy var loginView = SwitchItemView(title: L("Bei Anmeldung starten", "Launch at Login")) { [weak self] on in
        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
        catch { Log.write("launch at login: \(error.localizedDescription)") }
        self?.refresh()
    }
    private let statusLine = StatusLineView()
    private let durationMenu = NSMenu()
    private let durationItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private var ticker: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["moonKey": true])
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "Espresso"
        statusItem.button?.target = self
        statusItem.button?.action = #selector(clicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        buildMenu()
        keeper.onChange = { [weak self] in self?.refresh() }
        keeper.restore()
        displayOff.usesMoonKey = UserDefaults.standard.bool(forKey: "moonKey")
        watchPower()
        watchSleep()
        // Espresso --preview <seconds>: open the menu once, to look at it.
        if let index = CommandLine.arguments.firstIndex(of: "--preview") {
            let seconds = CommandLine.arguments.dropFirst(index + 1).first.flatMap(Double.init) ?? 3
            // --minutes <n>: with a period running. Without it: without end.
            let minutes = CommandLine.arguments.firstIndex(of: "--minutes").flatMap { CommandLine.arguments.dropFirst($0 + 1).first }.flatMap(Int.init)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self else { return }
                if let minutes { self.keeper.activate(minutes: minutes) }
                let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.menu.cancelTracking() } }
                RunLoop.main.add(timer, forMode: .common)
                self.statusItem.menu = self.menu
                self.statusItem.button?.performClick(nil)
                self.statusItem.menu = nil
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) { displayOff.usesMoonKey = false }

    /// Click: on or off. Right click or Control-click: the menu.
    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else { keeper.toggle() }
    }

    // MARK: Menu

    private func buildMenu() {
        menu.delegate = self
        menu.autoenablesItems = false
        menu.showsStateColumn = false
        menu.minimumWidth = SwitchItemView.width
        menu.addItem(item(activeView))
        menu.addItem(item(statusLine))
        let forever = NSMenuItem(title: L("Dauerhaft", "Without End"), action: #selector(chooseDuration), keyEquivalent: "")
        forever.target = self
        durationMenu.addItem(forever)
        durationMenu.addItem(.separator())
        for entry in Self.durations {
            let item = NSMenuItem(title: L(entry.de, entry.en), action: #selector(chooseDuration), keyEquivalent: "")
            item.target = self
            item.tag = entry.minutes
            durationMenu.addItem(item)
        }
        durationItem.submenu = durationMenu
        menu.addItem(durationItem)
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: L("Bildschirm", "Display")))
        let off = NSMenuItem(title: L("Jetzt ausschalten", "Turn Off Now"), action: #selector(turnDisplayOff), keyEquivalent: "")
        off.target = self
        menu.addItem(off)
        menu.addItem(item(displayView))
        menu.addItem(item(moonView))
        menu.addItem(.separator())
        menu.addItem(item(batteryView))
        menu.addItem(item(loginView))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L("Espresso beenden", "Quit Espresso"), action: #selector(NSApplication.terminate), keyEquivalent: "q"))
    }

    private func item(_ view: NSView) -> NSMenuItem {
        let item = NSMenuItem()
        item.view = view
        return item
    }

    @objc private func chooseDuration(_ sender: NSMenuItem) {
        // Tag 0: without end.
        sender.tag == 0 ? keeper.activate(until: nil) : keeper.activate(minutes: sender.tag)
    }

    @objc private func turnDisplayOff() { displayOff.perform(after: 1) }

    func menuNeedsUpdate(_ menu: NSMenu) { refresh() }

    private var statusText: String {
        guard keeper.isActive else { return L("Aus: Der Mac darf einschlafen", "Off: the Mac may sleep") }
        if keeper.isPausedByBattery { return L("Pause: Akku fast leer", "Paused: battery low") }
        guard let end = keeper.end else { return L("Wach: dauerhaft", "Awake: without end") }
        let time = end.formatted(date: Calendar.current.isDateInToday(end) ? .omitted : .abbreviated, time: .shortened)
        return L("Wach: noch \(Remaining.exact(until: end)), bis \(time) Uhr", "Awake: \(Remaining.exact(until: end)) left, until \(time)")
    }

    private func refresh() {
        activeView.isOn = keeper.isActive
        displayView.isOn = keeper.keepsDisplayOn
        moonView.isOn = UserDefaults.standard.bool(forKey: "moonKey")
        batteryView.isOn = keeper.pausesOnLowBattery
        loginView.isOn = SMAppService.mainApp.status == .enabled
        durationItem.title = L("Dauer: ", "Duration: ") + durationName
        for item in durationMenu.items {
            item.state = keeper.isActive && item.tag == (keeper.minutes ?? 0) && !item.isSeparatorItem
                && (item.tag != 0 || keeper.end == nil) ? .on : .off
        }
        statusItem.button?.image = MenuBarIcon.image(active: keeper.holdsSystem)
        refreshTime()
        let runs = keeper.isActive && keeper.end != nil
        if runs, ticker == nil {
            // Also while the menu is open.
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refreshTime() } }
            timer.tolerance = 0.1
            RunLoop.main.add(timer, forMode: .common)
            ticker = timer
        } else if !runs { ticker?.invalidate(); ticker = nil }
    }

    private var durationName: String {
        guard keeper.isActive else { return L("aus", "off") }
        guard keeper.end != nil else { return L("dauerhaft", "without end") }
        guard let entry = Self.durations.first(where: { $0.minutes == keeper.minutes }) else { return L("begrenzt", "limited") }
        return L(entry.de, entry.en)
    }

    /// The mode next to the cup: ∞, the time left, or nothing when the Mac may sleep.
    private func refreshTime() {
        let mark = !keeper.isActive ? "" : keeper.isPausedByBattery ? "–" : keeper.end.map(Remaining.short) ?? "∞"
        if statusItem.button?.title != mark {
            statusItem.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.menuBarFont(ofSize: 0).pointSize, weight: .regular)
            statusItem.button?.imagePosition = mark.isEmpty ? .imageOnly : .imageLeading
            statusItem.button?.title = mark
        }
        statusLine.text = statusText
        statusItem.button?.toolTip = "Espresso – \(statusText)"
        statusItem.button?.setAccessibilityLabel("Espresso, \(statusText)")
    }

    // MARK: The Mac

    private func watchPower() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            MainActor.assumeIsolated { Unmanaged<StatusMenuController>.fromOpaque(context).takeUnretainedValue().keeper.update() }
        }, context)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    /// Sleep in spite of Espresso (closed lid, Apple menu, empty battery) is written down.
    private func watchSleep() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.sleptAt = Date()
                Log.write("Mac goes to sleep (Espresso \(self.keeper.holdsSystem ? "ACTIVE" : "inactive"))")
            }
        }
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                Log.write("Mac awake again after \(Int(-(self.sleptAt ?? Date()).timeIntervalSinceNow / 60)) min")
                self.keeper.update()
            }
        }
        center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { _ in Log.write("displays are off") }
        center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in Log.write("displays are on") }
    }
}

/// The time left, rounded up, so that a period of 2 hours starts at 2:00.
enum Remaining {
    static func seconds(until end: Date, now: Date = Date()) -> Int { max(0, Int(end.timeIntervalSince(now).rounded(.up))) }

    /// For the menu: 1:59:42 or 14:59.
    static func exact(until end: Date) -> String { exact(seconds(until: end)) }
    static func exact(_ s: Int) -> String {
        s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// For the menu bar: "2:00 h", "15 min", "42 s".
    static func short(until end: Date) -> String { short(seconds(until: end)) }
    static func short(_ s: Int) -> String {
        if s < 60 { return "\(s) s" }
        let minutes = (s + 59) / 60
        return minutes >= 60 ? String(format: "%d:%02d h", minutes / 60, minutes % 60) : "\(minutes) min"
    }
}

/// The line under the main switch: mode and time left, readable and with digits that do not jump.
final class StatusLineView: NSView {
    private let label = NSTextField(labelWithString: " ")
    var text: String {
        get { label.stringValue }
        set { if label.stringValue != newValue { label.stringValue = newValue } }
    }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: SwitchItemView.width, height: 24))
        autoresizingMask = [.width]
        label.font = .monospacedDigitSystemFont(ofSize: NSFont.menuFont(ofSize: 0).pointSize, weight: .semibold)
        label.textColor = .labelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -14),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }
}

/// The mark in the menu bar: the delivered drawing if it is in the bundle, else a system symbol.
enum MenuBarIcon {
    static func image(active: Bool) -> NSImage? {
        let name = active ? "menu-active" : "menu-inactive"
        let image = Bundle.main.url(forResource: name, withExtension: "svg").flatMap(NSImage.init(contentsOf:))
            ?? NSImage(systemSymbolName: active ? "cup.and.saucer.fill" : "cup.and.saucer", accessibilityDescription: "Espresso")
        if image?.isValid == true, Bundle.main.url(forResource: name, withExtension: "svg") != nil { image?.size = NSSize(width: 18, height: 18) }
        image?.isTemplate = true
        return image
    }
}

/// A menu row with a switch, as in Pegel.
final class SwitchItemView: NSView {
    static let width: CGFloat = 330
    private let toggle = NSSwitch()
    private let onChange: (Bool) -> Void

    var isOn: Bool {
        get { toggle.state == .on }
        set { toggle.state = newValue ? .on : .off }
    }

    init(title: String, onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 26))
        autoresizingMask = [.width]
        let label = NSTextField(labelWithString: title)
        label.font = .menuFont(ofSize: 0)
        label.textColor = .labelColor
        toggle.controlSize = .mini
        toggle.target = self
        toggle.action = #selector(toggled)
        toggle.setAccessibilityLabel(title)
        for view in [label, toggle] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            toggle.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            toggle.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -8),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    @objc private func toggled() { onChange(isOn) }
}
