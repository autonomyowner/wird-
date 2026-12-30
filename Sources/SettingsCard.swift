import SwiftUI

/// Opens from the three dots. It lives inside the window rather than in a system menu, so it stays
/// open when another app takes focus and only closes when you click outside it or press Esc.
struct SettingsCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("Appearance") {
                Segments(options: [(Look.light, "Light"), (.dark, "Dark"), (.auto, "Match Mac")], selected: store.look) { ui.setLook($0) }
            }
            group("Dhikr reminder") {
                Segments(options: [(30, "30m"), (60, "1h"), (120, "2h"), (0, "Off")], selected: store.saved.reminderMinutes) { ui.setReminder($0) }
            }
            group("Dhikr numbers") {
                Segments(options: [(false, "١٢٣"), (true, "123")], selected: store.saved.plainDigits ?? false) { v in store.update { $0.plainDigits = v } }
            }
            Toggle(isOn: Binding(get: { store.saved.sound }, set: { v in store.update { $0.sound = v } })) {
                Text("Sounds").font(.system(size: 13, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(SoftSwitch())
            Rectangle().fill(Theme.hairline).frame(height: 1)
            VStack(spacing: 2) {
                row(store.saved.counter == true ? "Hide floating counter" : "Show floating counter", "pin") { close(); ui.toggleCounter() }
                row("Show a dhikr now", "sparkles") { close(); ui.showDhikr() }
                row("Hide window", "eye.slash") { close(); ui.hide() }
                row("Quit Wird", "power") { NSApp.terminate(nil) }
            }
            .padding(.horizontal, -8)
        }
        .padding(16)
        .frame(width: 272)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card)
            .shadow(color: Theme.shadow.opacity(0.25), radius: 20, y: 10))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.hairline))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture {}
    }

    private func close() { withAnimation(Theme.spring) { ui.settingsOpen = false } }

    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold))
            content()
        }
    }

    private func row(_ title: String, _ icon: String, _ act: @escaping () -> Void) -> some View {
        SettingsRow(title: title, icon: icon, act: act)
    }
}

private struct SettingsRow: View {
    let title: String, icon: String
    let act: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: act) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.leaf).frame(width: 20)
                Text(title).font(.system(size: 13, weight: .medium))
                Spacer()
            }
            .padding(.horizontal, 8).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(hover ? Theme.secondary : .clear))
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .onHover { hover = $0 }
    }
}

/// An iOS-style segmented control.
struct Segments<T: Hashable>: View {
    let options: [(T, String)]
    let selected: T
    let pick: (T) -> Void
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { value, name in
                let on = value == selected
                Button { withAnimation(Theme.spring) { pick(value) } } label: {
                    Text(name).font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(on ? Theme.onLime : Theme.muted)
                        .frame(maxWidth: .infinity).frame(height: 28)
                        .background { if on { Capsule().fill(Theme.lime).matchedGeometryEffect(id: "on", in: ns) } }
                }
                .buttonStyle(PressStyle(scale: 0.96))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.secondary))
    }
}
