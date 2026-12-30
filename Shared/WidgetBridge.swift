import Foundation

/// Something tapped on a widget, waiting for the app to record it.
struct WidgetAction: Codable, Equatable {
    enum Kind: String, Codable { case complete, dhikr }
    var kind: Kind
    var task: UUID?
    var date = Date()
}

/// How the app and its widgets share one folder. Only the app writes data.json. A widget leaves small
/// action files next to it, so the two never overwrite each other.
enum WidgetBridge {
    static let testFolder = ProcessInfo.processInfo.environment["WIRD_DATA_DIR"]
    static var isTest: Bool { testFolder != nil }

    static var folder: URL {
        if let testFolder { return URL(fileURLWithPath: testFolder) }
        // The widget is sandboxed, so its usual home folder isn't the real one. Ask for the real one.
        let home = getpwuid(getuid()).flatMap { String(validatingUTF8: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/Wird")
    }
    static var dataFile: URL { folder.appendingPathComponent("data.json") }
    private static var actions: URL { folder.appendingPathComponent("actions") }

    /// What the widget should show now: the saved data plus any taps the app hasn't recorded yet.
    static func snapshot() -> Saved {
        var s = (try? Data(contentsOf: dataFile)).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        pending().forEach { s.apply($0.1) }
        return s
    }

    static func pending() -> [(URL, WidgetAction)] {
        let files = (try? FileManager.default.contentsOfDirectory(at: actions, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { f in (try? Data(contentsOf: f)).flatMap { try? JSONDecoder().decode(WidgetAction.self, from: $0) }.map { (f, $0) } }
            .sorted { $0.1.date < $1.1.date }
    }

    static func post(_ a: WidgetAction) throws {
        try FileManager.default.createDirectory(at: actions, withIntermediateDirectories: true)
        try JSONEncoder().encode(a).write(to: actions.appendingPathComponent("\(UUID().uuidString).json"), options: .atomic)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), signal, nil, nil, true)
    }

    // MARK: Waking the app

    private static let signal = CFNotificationName("com.dibaw.wird.actions" as CFString)
    @MainActor private static var onSignal: () -> Void = {}

    @MainActor static func listen(_ act: @escaping @MainActor () -> Void) {
        onSignal = act
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
            DispatchQueue.main.async { WidgetBridge.onSignal() }
        }, signal.rawValue, nil, .deliverImmediately)
    }
}
