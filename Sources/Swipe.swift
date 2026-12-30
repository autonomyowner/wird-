import SwiftUI

/// iOS-style row swiping, shared by mouse drags and two-finger trackpad swipes.
/// Left: small swipe parks the row open on a Delete button, long swipe deletes. Right: completes.
@MainActor
final class SwipeController: ObservableObject {
    static let openOffset: CGFloat = -72
    static let completeAt: CGFloat = 78

    @Published private(set) var rowID: UUID?
    @Published private(set) var offset: CGFloat = 0
    /// Where each row sits in the window, measured from the top left.
    var frames: [UUID: CGRect] = [:]
    var listFrame = CGRect.zero
    /// A deleted row keeps its frame while it fades out, so it has to be ruled out here.
    var isLive: (UUID) -> Bool = { _ in true }
    /// Finds the row under the pointer when a gesture starts, so it's right even after rows have moved.
    lazy var locate: (NSEvent) -> UUID? = { [unowned self] e in
        guard let h = e.window?.contentView?.bounds.height else { return nil }
        return row(at: CGPoint(x: e.locationInWindow.x, y: h - e.locationInWindow.y))
    }
    var rowWidth: CGFloat = 330
    var onDelete: ((UUID) -> Void)?
    var onComplete: ((UUID) -> Void)?

    private var base: CGFloat = 0
    private var armed = false
    var deleteAt: CGFloat { -rowWidth * 0.5 }

    func offset(for id: UUID) -> CGFloat { rowID == id ? offset : 0 }
    var willDelete: Bool { offset <= deleteAt }
    var willComplete: Bool { offset >= Self.completeAt }

    func row(at p: CGPoint) -> UUID? {
        guard listFrame.contains(p) else { return nil }
        return frames.first { $0.value.contains(p) && isLive($0.key) }?.key
    }

    func begin(_ id: UUID) {
        if rowID != id { offset = 0; rowID = id }
        base = offset
        armed = willDelete || willComplete
    }

    func move(_ translation: CGFloat) {
        guard rowID != nil else { return }
        var x = base + translation
        // Past the complete point the row resists, like a rubber band.
        if x > Self.completeAt { x = Self.completeAt + (x - Self.completeAt) * 0.35 }
        let crossing = (x <= deleteAt || x >= Self.completeAt) != armed
        if crossing {
            armed.toggle()
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(Theme.snappy) { offset = x }
        } else {
            offset = x
        }
    }

    func end() {
        guard let id = rowID else { return }
        if willDelete {
            delete(id)
        } else if willComplete {
            close()
            onComplete?(id)
        } else {
            withAnimation(Theme.spring) { offset = offset < -36 ? Self.openOffset : 0 }
        }
    }

    func delete(_ id: UUID) {
        rowID = id
        withAnimation(.easeOut(duration: 0.18)) { offset = -rowWidth - 30 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [self] in
            onDelete?(id)
            if rowID == id { rowID = nil; offset = 0 }
        }
    }

    func close() { withAnimation(Theme.spring) { offset = 0 } }

    // MARK: Trackpad

    private enum Axis { case undecided, horizontal, vertical }
    private var axis = Axis.vertical
    private var held: [NSEvent] = []
    private var travel: CGFloat = 0
    private var target: UUID?

    /// Returns nil when the event belongs to a row swipe and must not reach the scroll view.
    func scroll(_ e: NSEvent) -> NSEvent? {
        if !e.momentumPhase.isEmpty { return axis == .horizontal ? nil : e }
        if e.phase.contains(.began) {
            target = locate(e)
            axis = target == nil ? .vertical : .undecided
            travel = 0
            held = []
            if target != rowID, offset != 0 { close() }
        }
        guard !e.phase.isEmpty, !e.phase.contains(.mayBegin) else { return e }
        let dx = e.scrollingDeltaX, dy = e.scrollingDeltaY

        if axis == .undecided {
            if abs(dx) > abs(dy), let id = target {
                axis = .horizontal
                held = []
                begin(id)
            } else if abs(dy) > 0 || e.phase.contains(.ended) || e.phase.contains(.cancelled) {
                axis = .vertical
                // Hand back the start of the gesture that was held while deciding.
                held.forEach { $0.window?.sendEvent($0) }
                held = []
            } else {
                held.append(e)
                return nil
            }
        }
        guard axis == .horizontal else { return e }
        travel += dx
        move(travel)
        if e.phase.contains(.ended) || e.phase.contains(.cancelled) { end() }
        return nil
    }
}
