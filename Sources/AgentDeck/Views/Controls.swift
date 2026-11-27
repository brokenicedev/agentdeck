import AgentDeckKit
import SwiftUI

// MARK: - Page header

/// Title and actions of the current page, drawn by the root in the top bar.
struct PageHeaderInfo {
    var title: String
    var actions: AnyView?
}

struct PageHeaderKey: PreferenceKey {
    static var defaultValue: PageHeaderInfo? { nil }

    static func reduce(value: inout PageHeaderInfo?, nextValue: () -> PageHeaderInfo?) {
        if let next = nextValue() { value = next }
    }
}

extension View {
    func pageHeader(_ title: String) -> some View {
        preference(key: PageHeaderKey.self, value: PageHeaderInfo(title: title, actions: nil))
    }

    func pageHeader<Actions: View>(_ title: String, @ViewBuilder actions: () -> Actions) -> some View {
        preference(key: PageHeaderKey.self, value: PageHeaderInfo(title: title, actions: AnyView(actions())))
    }
}

// MARK: - Glass segmented control

/// Replaces the system segmented Picker: translucent container, selected segment on white "paper".
struct SegmentedPills<Value: Hashable>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String
    var symbol: ((Value) -> String?)? = nil
    var count: ((Value) -> Int?)? = nil
    var glyph: ((Value) -> AnyView?)? = nil

    var body: some View {
        let palette = model.palette(for: scheme)
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button {
                    selection = option
                } label: {
                    HStack(spacing: 5) {
                        if let glyph = glyph?(option) {
                            glyph
                        } else if let symbol = symbol?(option) {
                            Image(systemName: symbol).font(.caption)
                        }
                        Text(label(option))
                        if let count = count?(option) {
                            Text("\(count)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.callout.weight(selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(palette.isDark ? Color.white.opacity(0.14) : Color.white)
                                .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(palette.isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(palette.cardStroke.opacity(0.6), lineWidth: 1)
        )
        .fixedSize()
    }
}

// MARK: - Glass text field

/// Glass text field: `TextField(...).glassField()`.
struct GlassFieldModifier: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        let palette = model.palette(for: scheme)
        content
            .textFieldStyle(.plain)
            .focused($focused)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette.fieldFill))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(focused ? palette.accent.opacity(0.7) : palette.cardStroke, lineWidth: 1)
            )
    }
}

extension View {
    func glassField() -> some View {
        modifier(GlassFieldModifier())
    }
}

/// Tool picker with each tool's colors (replaces system radio buttons).
struct ToolChooser: View {
    @Binding var selection: ToolID
    let tools: [ToolID]

    var body: some View {
        SegmentedPills(
            selection: $selection, options: tools, label: \.displayName,
            glyph: { AnyView(ToolGlyph(tool: $0, size: 15)) }
        )
    }
}
