import AppKit

// Single instance: if RetroSpace is already running, ask it to toggle and exit.
let selfPID = ProcessInfo.processInfo.processIdentifier
let bundleID = Bundle.main.bundleIdentifier ?? "com.retrospace.app"
let alreadyRunning = NSRunningApplication
    .runningApplications(withBundleIdentifier: bundleID)
    .contains { $0.processIdentifier != selfPID }

if alreadyRunning {
    DarwinNotify.post(AppController.toggleNotification)
    exit(0)
}

let app = NSApplication.shared
let controller = AppController()
app.delegate = controller
app.setActivationPolicy(.accessory) // no Dock icon, no menu bar
app.run()
