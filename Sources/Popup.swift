import SwiftUI

@MainActor
final class PopupState: ObservableObject {
    @Published var shown = false
    @Published var drag: CGFloat = 0
    @Published var title: String?
    @Published var task: TaskItem?
    var hovering = false
}

/// The card that slides in from the corner. It never takes keyboard focus from the app you're in.
struct PopupView: View {
    static let width: CGFloat = 348
    @EnvironmentObject var state: PopupState
    @EnvironmentObject var model: DhikrModel
    var dismiss: () -> Void
    var act: (PopupController.TaskAction, UUID) -> Void

    var body: some View {
        Group {
            if let t = state.task {
                TaskReminder(task: t, start: { act(.start, t.id) }, later: { act(.later, t.id) }, done: { act(.done, t.id) })
                    .modifier(PopupSurface())
            } else {
                dhikrCard
            }
        }
        .foregroundStyle(Theme.ink)
        .onHover { state.hovering = $0 }
        .offset(x: state.shown ? max(0, state.drag) : Self.width + 60)
        .simultaneousGesture(
            DragGesture(minimumDistance: 8)
                .onChanged { state.drag = $0.translation.width }
                .onEnded { g in
                    if g.translation.width > 80 { dismiss() } else { withAnimation(Theme.spring) { state.drag = 0 } }
                }
        )
        .padding(24)
    }

    private var dhikrCard: some View {
        Button { withAnimation(Theme.spring) { model.say() } } label: {
            VStack(alignment: .leading, spacing: 12) {
                if let title = state.title {
                    HStack(spacing: 8) {
                        Tiles(progress: 1, size: 18)
                        Text(title).font(.system(size: 13, weight: .semibold))
                        Spacer()
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        DhikrText(dhikr: model.current, size: 21).fixedSize(horizontal: false, vertical: true)
                        Text(model.current.source).font(.system(size: 11)).foregroundStyle(Theme.mutedOnMesh)
                    }
                    Spacer(minLength: 0)
                    DhikrCounter()
                }
            }
            .modifier(PopupSurface())
            .environment(\.layoutDirection, .rightToLeft)
        }
        .buttonStyle(PressStyle(scale: 0.98))
    }
}

struct PopupSurface: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(18)
            .frame(width: PopupView.width)
            .background(MeshBackground())
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.hairline))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: Theme.shadow.opacity(0.22), radius: 16, y: 8)
    }
}

@MainActor
final class PopupController {
    enum TaskAction { case start, later, done }
    var onTask: (TaskAction, UUID) -> Void = { _, _ in }

    var look: () -> Look = { .light }
    let state = PopupState()
    private let model: DhikrModel
    private let store: Store
    private var panel: NSPanel?
    private var token = 0
    var window: NSWindow? { panel }

    init(model: DhikrModel, store: Store) { self.model = model; self.store = store }

    func show(title: String? = nil, task: TaskItem? = nil) {
        if task == nil { model.next() }
        state.task = task
        state.title = title
        state.drag = 0
        state.hovering = false
        panel?.orderOut(nil)

        let host = MiniHost(rootView: PopupView(
            dismiss: { [weak self] in self?.dismiss() },
            act: { [weak self] a, id in self?.dismiss(); self?.onTask(a, id) })
            .environmentObject(state).environmentObject(model).environmentObject(store))
        let size = host.fittingSize
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.appearance = look().appearance
        p.contentView = host
        if let area = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame {
            p.setFrameOrigin(NSPoint(x: area.maxX - size.width + 8, y: area.maxY - size.height + 10))
        }
        panel = p
        state.shown = false
        p.orderFrontRegardless()
        DispatchQueue.main.async { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { self.state.shown = true } }
        token += 1
        // A task reminder waits longer, since it needs an answer.
        scheduleDismiss(token, after: task == nil ? 12 : 60)
    }

    private func scheduleDismiss(_ t: Int, after s: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in
            guard let self, self.token == t, self.state.shown else { return }
            // Stay while the pointer is on the card, so counting isn't interrupted.
            if self.state.hovering { self.scheduleDismiss(t, after: 3) } else { self.dismiss() }
        }
    }

    func dismiss() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.95)) { state.shown = false }
        let old = panel
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { old?.orderOut(nil) }
    }
}
