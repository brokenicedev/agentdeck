import AgentDeckKit
import SwiftUI

struct ItemDetailPage: View {
    @Environment(AppModel.self) private var model
    let itemID: String
    @State private var copyRequest: CopyRequest?
    @State private var revealSecrets = false
    @State private var confirmDelete = false
    @State private var showSource = false
    @State private var runAgent: ConfigItem?
    @State private var preview: PreviewContent?

    var body: some View {
        if let item = model.item(id: itemID) {
            content(item)
                .pageHeader(item.name)
                .sheet(item: $copyRequest) { CopySheet(request: $0) }
                .confirmationDialog(tr("Delete “{1}”?", item.name), isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button(tr("Delete"), role: .destructive) {
                        model.remove([item], label: tr("Deleted · {1}", item.name))
                        if !model.path.isEmpty { model.path.removeLast() }
                    }
                } message: {
                    Text(item.readers.count > 1
                         ? tr("It will disappear for {1}. A backup is saved.", item.readers.map(\.displayName).joined(separator: ", "))
                         : tr("A backup is saved, restorable from Settings › Backups."))
                }
        } else {
            ContentUnavailableView(tr("Item no longer available"), systemImage: "questionmark.folder",
                                   description: Text(tr("It may have been moved or deleted. Go back and refresh.")))
        }
    }

    private func content(_ item: ConfigItem) -> some View {
        // Only tools that see the item or could see it (they support that kind here).
        let scopeTools = model.tools(for: item.location.scope).filter { tool in
            item.readers.contains(tool)
                || Catalog.writeRule(kind: item.kind, tool: tool, scope: item.location.scope.ruleScope,
                                     rules: model.rules) != nil
        }
        let occurrences = model.occurrences(of: item)

        return Page {
            hero(item)

            SectionCard(tr("Who sees it")) {
                DividedForEach(scopeTools) { tool in
                    toolRow(item: item, tool: tool)
                }
            }

            SectionCard(tr("Location")) {
                CheckRow(
                    title: item.location.displayPath(home: model.home),
                    detail: positionDetail(item),
                    status: item.location.readOnly ? .info : .ok
                ) {
                    HStack {
                        Button(tr("Show in Finder")) { model.reveal(item.fileURL) }
                            .buttonStyle(.soft)
                        Button(tr("Open")) { model.open(item) }
                            .buttonStyle(.soft)
                    }
                }
            }

            if !occurrences.isEmpty {
                SectionCard(tr("Also in · {1}", String(occurrences.count))) {
                    DividedForEach(occurrences) { other in
                        Button {
                            model.push(.item(other.id))
                        } label: {
                            CheckRow(
                                title: model.title(for: other.location.scope),
                                detail: other.location.displayPath(home: model.home),
                                status: model.isSameContent(item, other) ? .ok : .warning
                            ) {
                                HStack(spacing: 8) {
                                    Chip(text: model.isSameContent(item, other) ? "identica" : "diversa",
                                         color: model.isSameContent(item, other) ? .green : .orange)
                                    ReaderBadges(readers: other.readers, size: 14)
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .hoverHighlight()
                    }
                }
            }

            if let server = item.server {
                serverSection(server)
            }

            SectionCard(tr("Content")) {
                HStack(spacing: 8) {
                    if (item.server?.secretCount ?? 0) > 0 {
                        Toggle(tr("Show sensitive values"), isOn: $revealSecrets)
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .font(.caption)
                    }
                    if item.text != nil {
                        SegmentedPills(selection: $showSource, options: [false, true],
                                       label: { $0 ? tr("Source") : tr("Preview") })
                        if !item.location.readOnly {
                            Button {
                                preview = .item(item, model: model, startInSource: true)
                            } label: {
                                Label(tr("Edit"), systemImage: "pencil")
                            }
                            .buttonStyle(.soft)
                        }
                    }
                }
            } content: {
                Group {
                    if let text = item.text, !showSource {
                        MarkdownView(text: text)
                            .padding(18)
                    } else {
                        ScrollView(.horizontal) {
                            Text(contentText(item))
                                .font(.system(.callout, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                        }
                        .frame(maxHeight: 520)
                    }
                }
            }
        }
        .previewSheet($preview)
        .sheet(item: $runAgent) { RunAgentSheet(item: $0) }
    }

    private func hero(_ item: ConfigItem) -> some View {
        HStack(alignment: .top, spacing: 18) {
            KindGlyph(kind: item.kind, size: 52)
            VStack(alignment: .leading, spacing: 6) {
                Text(item.name)
                    .font(.title.weight(.bold))
                    .textSelection(.enabled)
                HStack(spacing: 6) {
                    Chip(text: item.kind.singular, systemImage: Theme.symbol(item.kind), color: Theme.color(item.kind))
                    if let project = model.project(for: item.location.scope) {
                        Chip(text: project.name, systemImage: "folder")
                    } else {
                        Chip(text: tr("Global"), systemImage: "globe", color: Theme.accent)
                    }
                    if item.isSymlink { Chip(text: "collegamento", systemImage: "link", color: .purple) }
                    if let plugin = item.location.pluginName {
                        Chip(text: tr("from plugin {1}", plugin), systemImage: "puzzlepiece.extension")
                    } else if item.location.readOnly {
                        Chip(text: tr("built into the tool"), systemImage: "lock.fill")
                    }
                }
                if let summary = item.summary, !summary.isEmpty {
                    Text(summary)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 20)
            VStack(alignment: .trailing, spacing: 8) {
                if item.kind == .agent {
                    Button {
                        runAgent = item
                    } label: {
                        Label(tr("Run…"), systemImage: "play.fill")
                    }
                    .buttonStyle(.gradient([Semantic.success, Color(hex: 0x1FA7BC)]))
                }
                Button {
                    copyRequest = CopyRequest(item: item, preset: nil)
                } label: {
                    Label(tr("Copy to…"), systemImage: "doc.on.doc")
                }
                .buttonStyle(.gradient)
                if !item.location.readOnly {
                    Button {
                        confirmDelete = true
                    } label: {
                        Label(tr("Delete…"), systemImage: "trash")
                    }
                    .buttonStyle(.soft(Semantic.danger))
                }
            }
        }
        .padding(22)
        .card()
    }

    private func toolRow(item: ConfigItem, tool: ToolID) -> some View {
        let sees = item.readers.contains(tool)
        let origin = item.location.origins[tool] ?? .native
        let supported = Catalog.writeRule(kind: item.kind, tool: tool, scope: item.location.scope.ruleScope,
                                          rules: model.rules) != nil
        let detail: String
        if sees {
            detail = origin == .native ? tr("Sees it · native path") : tr("Sees it · through a {1} read", origin.displayName)
        } else if supported {
            detail = tr("Doesn't see it")
        } else {
            detail = (item.location.scope.isGlobal ? tr("Doesn't support global {1}", item.kind.lowercasedPlural) : tr("Doesn't support project {1}", item.kind.lowercasedPlural))
        }
        return HStack(spacing: 0) {
            ToolGlyph(tool: tool, size: 26)
                .padding(.leading, 16)
            CheckRow(title: tool.displayName, detail: detail, status: sees ? .ok : (supported ? .info : .ok)) {
                if !sees && supported {
                    Button(tr("Make available")) {
                        copyRequest = CopyRequest(item: item, preset: CopyTarget(scope: item.location.scope, tool: tool))
                    }
                    .buttonStyle(.soft)
                }
            }
        }
    }

    private func positionDetail(_ item: ConfigItem) -> String {
        var parts: [String] = []
        if let label = item.location.label { parts.append(tr(label).capitalized) }
        parts.append(tr("Managed by {1}", item.location.owner.displayName))
        if item.isSymlink, let target = item.resolvedURL {
            parts.append(tr("link to {1}", model.abbreviate(target.path)))
        }
        if let plugin = item.location.plugin {
            parts.append(tr("plugin {1}: update or remove it with /plugin in Claude Code", plugin))
        } else if item.location.readOnly {
            parts.append(tr("not editable"))
        }
        return parts.joined(separator: " · ")
    }

    private func serverSection(_ server: MCPServer) -> some View {
        SectionCard("Server") {
            CheckRow(title: server.isRemote ? tr("Remote (HTTP)") : tr("Local (stdio)"),
                     detail: server.summary, status: .info)
            let secretKeys = MCPServer.secretKeys.flatMap { server.config[$0]?.objectValue?.keys ?? [] }
            if !secretKeys.isEmpty {
                Divider().padding(.leading, 16)
                CheckRow(title: tr("Variables and headers"),
                         detail: secretKeys.joined(separator: ", ") + (server.secretCount > 0 ? tr(" · {1} plain-text values", String(server.secretCount)) : ""),
                         status: server.secretCount > 0 ? .warning : .ok)
            }
        }
    }

    private func contentText(_ item: ConfigItem) -> String {
        switch item.content {
        case .text(let text):
            return text
        case .mcp(let server):
            var config = server.config
            if !revealSecrets {
                for key in MCPServer.secretKeys {
                    guard var values = config[key]?.objectValue else { continue }
                    for index in values.entries.indices {
                        if let value = values.entries[index].value.stringValue, !value.contains("${") {
                            values.entries[index].value = .string("••••••")
                        }
                    }
                    config[key] = .object(values)
                }
            }
            return JSONValue.object(JSONObject([.init(key: server.name, value: .object(config))])).serialized()
        }
    }
}
