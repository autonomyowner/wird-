import AppIntents

struct CompleteTask: AppIntent {
    static let title: LocalizedStringResource = "Complete task"
    static let isDiscoverable = false
    @Parameter(title: "Task") var task: String
    init() {}
    init(_ id: UUID) { task = id.uuidString }
    func perform() async throws -> some IntentResult {
        try WidgetBridge.post(WidgetAction(kind: .complete, task: UUID(uuidString: task)))
        return .result()
    }
}

struct CountDhikr: AppIntent {
    static let title: LocalizedStringResource = "Count dhikr"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult {
        try WidgetBridge.post(WidgetAction(kind: .dhikr))
        return .result()
    }
}
