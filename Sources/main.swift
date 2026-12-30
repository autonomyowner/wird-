import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    // NSApplication holds its delegate weakly, so keep it alive for as long as the app runs.
    withExtendedLifetime(delegate) { app.run() }
}
