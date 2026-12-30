import SwiftUI

@MainActor
final class DhikrModel: ObservableObject {
    @Published private(set) var current: Dhikr
    @Published private(set) var count = 0
    private let store: Store

    init(store: Store) {
        self.store = store
        current = Self.pool().randomElement()!
    }

    static func pool() -> [Dhikr] { Dhikr.pool(hour: Calendar.current.component(.hour, from: Date())) }

    func next() {
        current = Self.pool().filter { $0 != current }.randomElement() ?? current
        count = 0
    }

    func say() {
        if let t = current.target, count >= t { return next() }
        count += 1
        store.addDhikr()
        if count == current.target { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
    }
}
