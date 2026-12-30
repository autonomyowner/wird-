import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    #if SELFTEST
    app.setActivationPolicy(.accessory)
    #else
    app.setActivationPolicy(.regular)
    #endif
    // NSApplication holds its delegate weakly, so keep it alive for as long as the app runs.
    withExtendedLifetime(delegate) { app.run() }
}
