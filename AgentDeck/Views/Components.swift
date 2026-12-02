import AgentDeckKit
import AppKit
import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

@MainActor
enum Theme {
    /// Accent of the current theme: updated by the root when preset or scheme change.
    static var accent = Color(hex: 0x1F6FEB)
    static let separator = Color(nsColor: .separatorColor)
    /// Colors of sidebar icons and avatars (vivid, as in Snowflake).
    static let projectPalette: [Color] = [
        Color(hex: 0x3B82F6), Color(hex: 0xF59E0B), Color(hex: 0x8B5CF6), Color(hex: 0x14B8A6),
        Color(hex: 0xEC4899), Color(hex: 0x22C55E), Color(hex: 0x6366F1), Color(hex: 0xF97316),
    ]

    static func update(from palette: Palette) {
        accent = palette.accent
    }

    static func color(_ tool: ToolID) -> Color {
        switch tool {
        case .claudeCode: Color(hex: 0xD97757)
        case .cursor: Color(hex: 0x5B6170)
        case .codex: Color(hex: 0x10A37F)
        case .claudeDesktop: Color(hex: 0xB8562F)
        }
    }

    static func symbol(_ tool: ToolID) -> String {
        switch tool {
        case .claudeCode: "asterisk"
        case .cursor: "cursorarrow.rays"
        case .codex: "chevron.left.forwardslash.chevron.right"
        case .claudeDesktop: "macwindow"
        }
    }

    static func color(_ kind: ItemKind) -> Color {
        switch kind {
        case .mcp: Color(hex: 0x3BA7FF)
        case .skill: Color(hex: 0x8E81B1)
        case .rule: Color(hex: 0xFF6A00)
        case .instruction: Color(hex: 0x4BAC39)
        case .agent: Color(hex: 0x4B6584)
        case .command: Color(hex: 0x847A99)
        }
    }

    static func symbol(_ kind: ItemKind) -> String {
        switch kind {
        case .mcp: "server.rack"
        case .skill: "sparkles"
        case .rule: "list.bullet.rectangle"
        case .instruction: "doc.text"
        case .agent: "person.crop.square"
        case .command: "terminal"
        }
    }
}

extension ItemKind {
    var shortName: String {
        switch self {
        case .mcp: "MCP"
        case .skill: tr("Skills")
        case .rule: "Rules"
        case .instruction: tr("Instructions")
        case .agent: tr("Agents")
        case .command: tr("Commands")
        }
    }
}

// MARK: - Surfaces

/// Glass card: translucent white over the gradient background, light border, soft shadow.
struct CardModifier: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    var cornerRadius: CGFloat = 14
    var tint: Color?

    func body(content: Content) -> some View {
        let palette = model.palette(for: scheme)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(model.reduceTransparency ? palette.cardSolid : palette.cardFill)
                    if let tint {
                        shape.fill(LinearGradient(colors: [tint.opacity(0.14), tint.opacity(0.05)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                }
            }
            .overlay(shape.strokeBorder(tint.map { $0.opacity(0.35) } ?? palette.cardStroke, lineWidth: 1))
            .shadow(color: .black.opacity(palette.isDark ? 0.25 : 0.05), radius: 10, y: 3)
    }
}

extension View {
    func card(cornerRadius: CGFloat = 14, tint: Color? = nil) -> some View {
        modifier(CardModifier(cornerRadius: cornerRadius, tint: tint))
    }

    /// Hover background for clickable rows.
    func hoverHighlight() -> some View {
        modifier(HoverHighlight())
    }
}

private struct HoverHighlight: ViewModifier {
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background(hovering ? Color.primary.opacity(0.04) : .clear)
            .onHover { hovering = $0 }
    }
}

// MARK: - Page structure

/// Standard page: description line, controls bar, content, over the theme's gradient background.
struct Page<Controls: View, Content: View>: View {
    @Environment(AppModel.self) private var model
    var description: String?
    @ViewBuilder var controls: Controls
    @ViewBuilder var content: Content

    init(description: String? = nil, @ViewBuilder controls: () -> Controls, @ViewBuilder content: () -> Content) {
        self.description = description
        self.controls = controls()
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: model.density.sectionSpacing) {
                if let description {
                    Text(description)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                controls
                content
            }
            .padding(.horizontal, 32)
            .padding(.top, 10)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollContentBackground(.hidden)
    }
}

extension Page where Controls == EmptyView {
    init(description: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(description: description, controls: { EmptyView() }, content: content)
    }
}

/// Search field with magnifier and ⌘F hint.
struct SearchBox: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Binding var text: String
    var prompt = tr("Search")
    @FocusState private var focused: Bool

    var body: some View {
        let palette = model.palette(for: scheme)
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .focused($focused)
            if text.isEmpty {
                Text("⌘F")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .frame(minWidth: 170, maxWidth: 290)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette.fieldFill))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(focused ? palette.accent.opacity(0.7) : palette.cardStroke, lineWidth: 1)
        )
        .background {
            Button(tr("Search")) { focused = true }
                .keyboardShortcut("f")
                .opacity(0)
                .frame(width: 0, height: 0)
        }
    }
}

/// Round translucent icon-only button (e.g. Refresh).
struct RoundIconButton: View {
    let systemImage: String
    let help: String
    var spinning = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if spinning {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 32, height: 32)
            .card(cornerRadius: 16)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Colored rounded square with a white symbol (sidebar and header icons).
struct IconTile: View {
    let systemImage: String
    let color: Color
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .fill(LinearGradient(colors: [color.opacity(0.85), color], startPoint: .top, endPoint: .bottom))
            )
    }
}

/// Tile with icon, big number, label and caption.
struct StatTile<Icon: View>: View {
    var value: String
    var total: String?
    var label: String
    var caption: String?
    var tint: Color = .primary
    var isSelected = false
    @ViewBuilder var icon: Icon

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                icon.frame(width: 26, height: 26)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(value)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    if let total {
                        Text(total)
                            .font(.title3.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.callout.weight(.semibold))
                if let caption {
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.leading, 38)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tint: isSelected ? tint : nil)
        .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

extension StatTile where Icon == AnyView {
    init(systemImage: String, tint: Color, value: String, total: String? = nil, label: String,
         caption: String? = nil, isSelected: Bool = false) {
        self.init(value: value, total: total, label: label, caption: caption, tint: tint, isSelected: isSelected) {
            AnyView(IconTile(systemImage: systemImage, color: tint, size: 26))
        }
    }
}

/// Highlighted status card: tinted, round gradient icon with glow, main button.
struct HeroCard<Actions: View>: View {
    let systemImage: String
    let tint: Color
    let title: String
    let caption: String
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 22) {
            Image(systemName: systemImage)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 62, height: 62)
                .background(Circle().fill(LinearGradient(colors: [tint.opacity(0.75), tint],
                                                         startPoint: .top, endPoint: .bottom)))
                .shadow(color: tint.opacity(0.45), radius: 12, y: 4)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.title2.weight(.bold))
                Text(caption)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 16)
            actions
        }
        .padding(.horizontal, 30)
        .padding(.vertical, 26)
        .card(tint: tint)
    }
}

/// UPPERCASE section title with a card of rows below.
struct SectionCard<Accessory: View, Content: View>: View {
    let title: String
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    init(_ title: String, @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content) {
        self.title = title
        self.accessory = accessory()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .lastTextBaseline) {
                SectionTitle(text: title)
                Spacer()
                accessory
            }
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}

extension SectionCard where Accessory == EmptyView {
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.init(title, accessory: { EmptyView() }, content: content)
    }
}

enum RowStatus {
    case ok, info, warning, error, neutral

    var symbol: String {
        switch self {
        case .ok: "checkmark"
        case .info: "info"
        case .warning: "exclamationmark"
        case .error: "xmark"
        case .neutral: "minus"
        }
    }

    @MainActor var color: Color {
        switch self {
        case .ok: Semantic.success
        case .info: Theme.accent
        case .warning: Semantic.warning
        case .error: Semantic.danger
        case .neutral: Color.secondary.opacity(0.5)
        }
    }
}

/// Filled circle with a white symbol (row status).
struct StatusCircle: View {
    let status: RowStatus
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: status.symbol)
            .font(.system(size: size * 0.46, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(status.color))
    }
}

/// Row with status circle, title, detail and a trailing action.
struct CheckRow<Trailing: View>: View {
    @Environment(AppModel.self) private var model
    let title: String
    let detail: String
    var status: RowStatus? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 13) {
            if let status {
                StatusCircle(status: status)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            trailing
        }
        .padding(.horizontal, 18)
        .padding(.vertical, model.density.rowPadding)
    }
}

extension CheckRow where Trailing == EmptyView {
    init(title: String, detail: String, status: RowStatus? = nil) {
        self.init(title: title, detail: detail, status: status) { EmptyView() }
    }
}

/// Neutral chip for metrics (e.g. "2 skills").
struct Chip: View {
    let text: String
    var systemImage: String?
    var color: Color = .secondary

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
        }
        .font(.caption)
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(color.opacity(0.11)))
    }
}

struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .tracking(0.3)
    }
}

// MARK: - Badges and glyphs

struct Badge: View {
    let text: String
    var color: Color = .secondary
    var systemImage: String?

    var body: some View {
        HStack(spacing: 3) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
        }
        .font(.caption2.weight(.semibold))
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .foregroundStyle(color)
        .background(Capsule().fill(color.opacity(0.14)))
    }
}

struct StatusDot: View {
    let active: Bool
    var color: Color = .green

    var body: some View {
        Circle()
            .fill(active ? color : Color.secondary.opacity(0.35))
            .frame(width: 7, height: 7)
    }
}

/// Real tool icons, read from the installed apps (so they always match the current logo).
/// Claude Code is a CLI without an app: it uses the Claude app icon.
@MainActor
enum ToolIcons {
    private static var cache: [ToolID: NSImage] = [:]
    private static var missing: Set<ToolID> = []

    private static func bundleIDs(_ tool: ToolID) -> [String] {
        switch tool {
        case .cursor: ["com.todesktop.230313mzl4w4u92"]
        case .claudeCode, .claudeDesktop: ["com.anthropic.claudefordesktop"]
        case .codex: ["com.openai.codex", "com.openai.chat"]
        }
    }

    static func icon(for tool: ToolID) -> NSImage? {
        if let cached = cache[tool] { return cached }
        if missing.contains(tool) { return nil }
        guard let url = bundleIDs(tool).lazy.compactMap({ NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }).first else {
            missing.insert(tool)
            return nil
        }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        cache[tool] = image
        return image
    }
}

struct ToolGlyph: View {
    let tool: ToolID
    var size: CGFloat = 18

    var body: some View {
        Group {
            if let icon = ToolIcons.icon(for: tool) {
                // App icons have built-in transparent padding: draw them slightly larger.
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: size * 1.18, height: size * 1.18)
                    .frame(width: size, height: size)
            } else {
                Image(systemName: Theme.symbol(tool))
                    .font(.system(size: size * 0.52, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(
                        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                            .fill(Theme.color(tool).gradient)
                    )
            }
        }
        .help(tool.displayName)
    }
}

struct KindGlyph: View {
    let kind: ItemKind
    var size: CGFloat = 26

    var body: some View {
        Image(systemName: Theme.symbol(kind))
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(Theme.color(kind))
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .fill(Theme.color(kind).opacity(0.15))
            )
    }
}

struct ReaderBadges: View {
    let readers: [ToolID]
    var size: CGFloat = 16

    var body: some View {
        HStack(spacing: 3) {
            ForEach(readers) { tool in
                ToolGlyph(tool: tool, size: size)
            }
        }
    }
}

struct CountPill: View {
    let count: Int
    var color: Color = .secondary

    var body: some View {
        Text("\(count)")
            .font(.caption.monospacedDigit().weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 1)
            .foregroundStyle(color)
            .background(Capsule().fill(color.opacity(0.14)))
    }
}

/// Avatar with initials, or the project's favicon if it has one.
struct ProjectIcon: View {
    let project: Project
    var size: CGFloat = 22
    @State private var image: NSImage?

    private static let candidates = [
        "public/favicon.png", "public/apple-touch-icon.png", "public/favicon.ico",
        "web/favicon.png", "assets/icon.png", "assets/images/icon.png", "static/favicon.png",
        "app/favicon.ico", "src/app/favicon.ico", "favicon.png", "favicon.ico", "icon.png", "logo.png",
    ]

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(size * 0.1)
                    .background(Color.white)
            } else {
                Text(initials)
                    .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                    .frame(width: size, height: size)
                    .background(color.opacity(0.16))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .task(id: project.path) {
            image = Self.findIcon(in: project.path)
        }
    }

    private var initials: String {
        let words = project.name.split(whereSeparator: { " -_.".contains($0) })
        let letters = words.count > 1 ? words.prefix(2).compactMap(\.first) : Array(project.name.prefix(2))
        return String(letters).uppercased()
    }

    private var color: Color {
        let hash = project.name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return Theme.projectPalette[hash % Theme.projectPalette.count]
    }

    private static func findIcon(in path: String) -> NSImage? {
        for candidate in candidates {
            let url = URL(fileURLWithPath: path).appending(path: candidate)
            if FileManager.default.fileExists(atPath: url.path), let image = NSImage(contentsOf: url) {
                return image
            }
        }
        return nil
    }
}

struct ToastView: View {
    let toast: ToastMessage

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: toast.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(toast.isError ? .orange : .green)
            Text(toast.text)
                .lineLimit(3)
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.separator.opacity(0.5)))
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    }
}

extension CopyStatus {
    var label: String {
        switch self {
        case .new: tr("New")
        case .identical: tr("Already identical")
        case .conflict: tr("Exists, different")
        case .blocked: tr("Not possible")
        }
    }

    var color: Color {
        switch self {
        case .new: .green
        case .identical: .secondary
        case .conflict: .orange
        case .blocked: .red
        }
    }

    var symbol: String {
        switch self {
        case .new: "plus.circle.fill"
        case .identical: "equal.circle.fill"
        case .conflict: "exclamationmark.circle.fill"
        case .blocked: "xmark.circle.fill"
        }
    }
}

// MARK: - Shared cells and rows

/// "Does the tool see this item?": ✓ if yes, + to make it available, – if the kind isn't supported.
struct ToolCell: View {
    @Environment(AppModel.self) private var model
    let item: ConfigItem
    let tool: ToolID
    let onCopy: (ConfigItem, CopyTarget?) -> Void

    var body: some View {
        if item.readers.contains(tool) {
            let origin = item.location.origins[tool] ?? .native
            VStack(spacing: 1) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.color(tool))
                if origin != .native {
                    Text(origin == .compat ? "compat." : tr("cust."))
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
            }
            .help(origin == .native
                  ? tr("{1} sees it (native path)", tool.displayName)
                  : tr("{1} sees it through a {2} read", tool.displayName, origin.displayName))
        } else {
            let target = CopyTarget(scope: item.location.scope, tool: tool)
            if Catalog.writeRule(kind: item.kind, tool: tool, scope: target.scope.ruleScope, rules: model.rules) != nil {
                Button {
                    onCopy(item, target)
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.title3)
                        .foregroundStyle(Color.secondary.opacity(0.7))
                }
                .buttonStyle(.borderless)
                .help(tr("{1} doesn't see it. Click to make it available.", tool.displayName))
            } else {
                Image(systemName: "minus")
                    .foregroundStyle(.quaternary)
                    .help(tr("{1} doesn't support {2} here", tool.displayName, item.kind.lowercasedPlural))
            }
        }
    }
}

/// Row of a path read by a tool, with status and items found.
struct LocationRow: View {
    @Environment(AppModel.self) private var model
    let location: SourceLocation
    var tool: ToolID?

    var body: some View {
        HStack(spacing: 10) {
            StatusDot(active: location.exists)
            Image(systemName: Theme.symbol(location.kind))
                .foregroundStyle(Theme.color(location.kind))
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(location.displayPath(home: model.home))
                    .font(.callout.monospaced())
                    .foregroundStyle(location.exists ? .primary : .secondary)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 6) {
                    Text(location.kind.displayName)
                    if let tool, let origin = location.origins[tool], origin != .native {
                        Text(tr("· {1} read", origin.displayName))
                    }
                    let others = location.readers.filter { $0 != tool }
                    if !others.isEmpty {
                        Text(tr("· shared with ") + others.map(\.displayName).joined(separator: ", "))
                    }
                    if location.readOnly {
                        Text(tr("· read-only"))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if location.exists {
                Chip(text: trCount(location.itemCount, one: "1 item", other: "{1} items"))
                Button {
                    model.reveal(location.url)
                } label: {
                    Image(systemName: "arrow.up.forward.square")
                }
                .buttonStyle(.borderless)
                .help(tr("Show in Finder"))
            } else {
                Text(tr("doesn't exist"))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }
}

/// Inserts a divider between the rows of a card.
struct DividedForEach<Data: RandomAccessCollection, Content: View>: View where Data.Element: Identifiable {
    let data: Data
    @ViewBuilder let content: (Data.Element) -> Content

    init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.content = content
    }

    var body: some View {
        ForEach(Array(data.enumerated()), id: \.element.id) { index, element in
            if index > 0 {
                Divider().padding(.leading, 16)
            }
            content(element)
        }
    }
}

/// Claude Desktop doesn't read skills from disk: they're uploaded from its settings.
/// Shown where skills are written, when Claude Desktop is installed.
struct ClaudeDesktopSkillNote: View {
    @Environment(AppModel.self) private var model
    let kind: ItemKind

    var body: some View {
        if kind == .skill && model.installed.contains(.claudeDesktop) {
            Label(tr("Claude Desktop: zip the skill folder and upload it from Settings → Capabilities → Skills."),
                  systemImage: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
