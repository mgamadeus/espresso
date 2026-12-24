import AppKit
import ServiceManagement

// Espresso --self-test: checks the switching against the system's own list, without menu and displays.
if CommandLine.arguments.contains("--self-test") {
    MainActor.assumeIsolated { SelfTest.run() }
}

// Espresso --login-item on | off | status (run the binary inside the installed bundle)
if let index = CommandLine.arguments.firstIndex(of: "--login-item") {
    let service = SMAppService.mainApp
    do {
        switch CommandLine.arguments.dropFirst(index + 1).first {
        case "on": try service.register()
        case "off": try service.unregister()
        default: break
        }
    } catch { print("failed:", error.localizedDescription) }
    print("login item:", service.status == .enabled ? "enabled" : "not enabled (\(service.status.rawValue))")
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let controller = StatusMenuController()
    app.delegate = controller
    app.setActivationPolicy(.accessory)
    // `kill` ends the app in order, so the moon key gets its own function back.
    signal(SIGTERM, SIG_IGN)
    let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
    term.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
    term.resume()
    app.run()
}
