import AgentDeckKit
import SwiftUI

/// What the preview sheet shows: an item on disk, or text from the marketplace.
struct PreviewContent: Identifiable {
    let id = UUID()
    var title: String
    var subtitle: String
    var kind: ItemKind?
    var text: String
    /// File to open/edit; nil for remote content.
    var fileURL: URL?
    var isEditable: Bool
    var isMarkdown: Bool
    var startInSource = false

    /// Preview of an item: SKILL.md for skills, the file for rules/agents/commands/instructions,
    /// the configuration (with secrets hidden) for MCP servers.
    @MainActor
    static func item(_ item: ConfigItem, model: AppModel, startInSource: Bool = false) -> PreviewContent {
        let subtitle = "\(item.kind.singular) · \(model.title(for: item.location.scope)) · \(item.location.displayPath(home: model.home))"
        switch item.content {
        case .mcp(let server):
            return PreviewContent(
                title: item.name, subtitle: subtitle, kind: .mcp,
                text: JSONValue.object(JSONObject([.init(key: server.name, value: .object(maskSecrets(server.config)))])).serialized(),
                fileURL: item.fileURL, isEditable: false, isMarkdown: false
            )
        case .text(let text):
            let url = item.isDirectory ? (item.resolvedURL ?? item.fileURL).appending(path: "SKILL.md") : item.fileURL
            return PreviewContent(
                title: item.name, subtitle: subtitle, kind: item.kind, text: text, fileURL: url,
                isEditable: !item.location.readOnly, isMarkdown: true, startInSource: startInSource
            )
        }
    }

    static func maskSecrets(_ config: JSONObject) -> JSONObject {
        var config = config
        for key in MCPServer.secretKeys {
            guard var values = config[key]?.objectValue else { continue }
            for index in values.entries.indices {
                if let value = values.entries[index].value.stringValue, !value.contains("${") {
                    values.entries[index].value = .string("••••••")
                }
            }
            config[key] = .object(values)
        }
        return config
    }
}

extension View {
    /// Presents the preview sheet for `content`.
    func previewSheet(_ content: Binding<PreviewContent?>) -> some View {
        sheet(item: content) { PreviewSheet(content: $0) }
    }
}

/// Small "eye" button that opens a preview.
struct PreviewButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "eye")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(tr("Preview"))
    }
}

struct PreviewSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let content: PreviewContent

    private enum Mode: Hashable { case preview, source }
    @State private var mode: Mode = .preview
    @State private var draft = ""

    private var changed: Bool { draft != content.text }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if let kind = content.kind { KindGlyph(kind: kind, size: 34) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(content.title).font(.title3.weight(.bold)).lineLimit(1)
                    Text(content.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                if content.isMarkdown {
                    SegmentedPills(selection: $mode, options: [.preview, .source],
                                   label: { $0 == .preview ? tr("Preview") : (content.isEditable ? tr("Edit") : tr("Source")) })
                }
            }
            .padding(18)

            Divider()

            Group {
                if mode == .source && content.isEditable {
                    TextEditor(text: $draft)
                        .font(.system(.callout, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(12)
                } else {
                    ScrollView {
                        Group {
                            if mode == .preview && content.isMarkdown {
                                MarkdownView(text: draft)
                            } else {
                                Text(draft)
                                    .font(.system(.callout, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(22)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            HStack(spacing: 8) {
                if let url = content.fileURL {
                    Button {
                        model.openFile(url)
                    } label: {
                        Label(tr("Open in Editor"), systemImage: "square.and.pencil")
                    }
                    .buttonStyle(.soft)
                    Button {
                        model.reveal(url)
                    } label: {
                        Label(tr("Show in Finder"), systemImage: "folder")
                    }
                    .buttonStyle(.soft)
                }
                Spacer()
                if content.isEditable && changed {
                    Button(tr("Discard changes")) { draft = content.text }
                        .buttonStyle(.soft(.secondary))
                    Button(tr("Save")) {
                        if let url = content.fileURL, model.saveFile(draft, to: url) { dismiss() }
                    }
                    .buttonStyle(.gradient)
                    .keyboardShortcut("s")
                }
                Button(tr("Close")) { dismiss() }
                    .buttonStyle(.soft(.secondary))
                    .keyboardShortcut(.cancelAction)
            }
            .padding(14)
        }
        .frame(width: 780, height: 640)
        .background(AppBackground())
        .onAppear {
            draft = content.text
            if content.startInSource && content.isEditable { mode = .source }
        }
    }
}

// MARK: - Markdown

/// Lightweight markdown renderer: frontmatter as chips, headings, lists, code blocks, quotes, paragraphs.
struct MarkdownView: View {
    let text: String

    private enum Block {
        case heading(Int, String)
        case paragraph(String)
        case bullets([String])
        case numbered([String])
        case code(String)
        case quote(String)
        case rule
    }

    var body: some View {
        let frontmatter = Frontmatter.parse(text)
        VStack(alignment: .leading, spacing: 12) {
            if frontmatter.hasFrontmatter, !frontmatter.order.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(frontmatter.order, id: \.self) { key in
                        let value = frontmatter.lists[key].map { $0.joined(separator: ", ") } ?? frontmatter.fields[key] ?? ""
                        Chip(text: value.isEmpty ? key : "\(key): \(value.count > 120 ? String(value.prefix(117)) + "…" : value)")
                    }
                }
                .padding(.bottom, 4)
            }
            ForEach(Array(blocks(frontmatter.hasFrontmatter ? frontmatter.body : text).enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func view(for block: Block) -> some View {
        switch block {
        case .heading(let level, let text):
            inline(text)
                .font(level == 1 ? .title2.weight(.bold) : level == 2 ? .title3.weight(.semibold) : .headline)
                .padding(.top, level <= 2 ? 6 : 2)
        case .paragraph(let text):
            inline(text).font(.callout).lineSpacing(2)
        case .bullets(let items):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").foregroundStyle(.secondary)
                        inline(item).font(.callout)
                    }
                }
            }
        case .numbered(let items):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(index + 1).").foregroundStyle(.secondary).monospacedDigit()
                        inline(item).font(.callout)
                    }
                }
            }
        case .code(let code):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.caption, design: .monospaced))
                    .padding(12)
            }
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.06)))
        case .quote(let text):
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2).fill(Theme.accent.opacity(0.6)).frame(width: 3)
                inline(text).font(.callout).foregroundStyle(.secondary)
            }
        case .rule:
            Divider()
        }
    }

    private func inline(_ text: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if let attributed = try? AttributedString(markdown: text, options: options) {
            return Text(attributed)
        }
        return Text(text)
    }

    private func blocks(_ text: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        var bullets: [String] = []
        var numbered: [String] = []
        var code: [String]?

        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: " "))) }
            if !bullets.isEmpty { blocks.append(.bullets(bullets)) }
            if !numbered.isEmpty { blocks.append(.numbered(numbered)) }
            paragraph = []
            bullets = []
            numbered = []
        }

        for rawLine in text.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if let lines = code {
                    blocks.append(.code(lines.joined(separator: "\n")))
                    code = nil
                } else {
                    flush()
                    code = []
                }
                continue
            }
            if code != nil {
                code?.append(rawLine)
                continue
            }
            if line.isEmpty {
                flush()
            } else if line.hasPrefix("#") {
                flush()
                let level = line.prefix(while: { $0 == "#" }).count
                blocks.append(.heading(level, line.dropFirst(level).trimmingCharacters(in: .whitespaces)))
            } else if line == "---" || line == "***" {
                flush()
                blocks.append(.rule)
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ") {
                if !paragraph.isEmpty || !numbered.isEmpty { flush() }
                bullets.append(String(line.dropFirst(2)))
            } else if let dot = line.firstIndex(of: "."), line[..<dot].allSatisfy(\.isNumber), !line[..<dot].isEmpty,
                      line[line.index(after: dot)...].hasPrefix(" ") {
                if !paragraph.isEmpty || !bullets.isEmpty { flush() }
                numbered.append(line[line.index(dot, offsetBy: 2)...].trimmingCharacters(in: .whitespaces))
            } else if line.hasPrefix(">") {
                flush()
                blocks.append(.quote(line.dropFirst().trimmingCharacters(in: .whitespaces)))
            } else if !bullets.isEmpty && rawLine.hasPrefix("  ") {
                bullets[bullets.count - 1] += " " + line
            } else {
                if !bullets.isEmpty || !numbered.isEmpty { flush() }
                paragraph.append(line)
            }
        }
        if let lines = code { blocks.append(.code(lines.joined(separator: "\n"))) }
        flush()
        return blocks
    }
}
