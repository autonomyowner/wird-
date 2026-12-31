import SwiftUI

/// A small istighfar counter, or salawat on Friday, that floats above every app. Click to count, drag to move. It never takes
/// keyboard focus, so you can keep typing where you were.
struct CounterView: View {
    static let size = CGSize(width: 218, height: 56)
    @EnvironmentObject var store: Store
    var close: () -> Void
    @State private var pressed = false
    @State private var hover = false

    var body: some View {
        let count = store.saved.number(store.todayLog.dhikr)
        let dhikr = store.counterDhikr, long = dhikr == salawat
        ZStack {
            HStack(spacing: 8) {
                Text(count)
                    .font(.system(size: 19, weight: .semibold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .foregroundStyle(Theme.onLime)
                    .padding(.horizontal, 8)
                    .frame(width: 84, height: 40)
                    .background(Capsule().fill(Theme.lime))
                    .scaleEffect(pressed ? 0.93 : 1)
                Spacer(minLength: 0)
                DhikrText(dhikr: dhikr, size: long ? 14 : 19).lineLimit(long ? 2 : 1).padding(.trailing, long ? 8 : 12)
                    .environment(\.layoutDirection, .rightToLeft)
                    .id(dhikr.text).transition(.opacity)
            }
            .padding(8)
            .allowsHitTesting(false)
            TapOrDrag(pressed: { p in withAnimation(Theme.snappy) { pressed = p } }) {
                withAnimation(Theme.snappy) { store.addDhikr() }
            }
            .accessibilityElement()
            .accessibilityLabel("\(dhikr.text), \(count) dhikr today")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { store.addDhikr() }
            .help("Click to count. Drag to move.")
            if hover {
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.muted)
                        .frame(width: 18, height: 18).background(Circle().fill(Theme.card))
                }
                .buttonStyle(PressStyle(scale: 0.85))
                .help("Hide the counter").accessibilityLabel("Hide the counter")
                .padding(4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .transition(.opacity)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Theme.background)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.hairline).allowsHitTesting(false))
        .foregroundStyle(Theme.ink)
        .onHover { h in withAnimation(Theme.snappy) { hover = h } }
    }
}

/// Counts on a click and moves the window on a drag, so the whole counter can do both.
private struct TapOrDrag: NSViewRepresentable {
    let pressed: (Bool) -> Void
    let tap: () -> Void

    final class Pad: NSView {
        var pressed: (Bool) -> Void = { _ in }
        var tap: () -> Void = {}
        private var down: NSEvent?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { down = event; pressed(true) }
        override func mouseDragged(with event: NSEvent) {
            guard let start = down else { return }
            let a = start.locationInWindow, b = event.locationInWindow
            // A hand tapping quickly wobbles a little, and that should still count.
            guard hypot(a.x - b.x, a.y - b.y) > 5 else { return }
            down = nil
            pressed(false)
            window?.performDrag(with: start)
        }
        override func mouseUp(with event: NSEvent) {
            guard down != nil else { return }
            down = nil
            pressed(false)
            tap()
        }
    }
    func makeNSView(context: Context) -> Pad { Pad() }
    func updateNSView(_ v: Pad, context: Context) { v.pressed = pressed; v.tap = tap }
}

@MainActor
final class CounterController {
    private let store: Store
    private(set) var window: NSPanel?

    init(store: Store) { self.store = store }

    /// Shows or hides it to match the saved choice, so it comes back when the app opens again.
    func refresh() {
        guard store.saved.counter == true else { window?.orderOut(nil); return }
        if window == nil { window = build() }
        window?.appearance = store.look.appearance
        window?.orderFrontRegardless()
    }

    private func build() -> NSPanel {
        let size = CounterView.size
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.title = "Wird counter"
        p.contentView = MiniHost(rootView: CounterView(close: { [weak self] in
            self?.store.update { $0.counter = false }
            self?.refresh()
        }).environmentObject(store))
        #if SELFTEST
        p.setFrameOrigin(NSPoint(x: -4000, y: 900))
        #else
        p.setFrameAutosaveName("WirdCounter")
        // First time, or the screen it was on is gone: start in the bottom right corner.
        let onScreen = NSScreen.screens.contains { $0.visibleFrame.contains(NSPoint(x: p.frame.midX, y: p.frame.midY)) }
        if p.frame.origin == .zero || !onScreen, let area = NSScreen.main?.visibleFrame {
            p.setFrameOrigin(NSPoint(x: area.maxX - size.width - 20, y: area.minY + 20))
        }
        #endif
        return p
    }
}
