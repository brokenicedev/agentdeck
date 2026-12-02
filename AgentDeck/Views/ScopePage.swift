import AgentDeckKit
import SwiftUI

/// Page of a project (or of global): the *effective* configuration, i.e. the project's
/// items plus the inherited global ones, with which tools see them.
struct ScopePage: View {
    @Environment(AppModel.self) private var model
    let scope: Scope

    @State private var kind: ItemKind = .skill
    @State private var didPickKind = false
    @State private var focusTool: ToolID?
    @State private var search = ""
    @State private var copyRequest: CopyRequest?
    @State private var importing = false
    @State private var newItem: NewItemRequest?
    @State private var renaming = false
    @State private var newName = ""

    private var result: ScanResult? { model.results[scope] }
    private var tools: [ToolID] { model.tools(for: scope) }

    private func matches(_ item: ConfigItem) -> Bool {
        let query = search.trimmingCharacters(in: .whitespaces)
        return query.isEmpty || item.name.localizedCaseInsensitiveContains(query)
            || (item.summary?.localizedCaseInsensitiveContains(query) ?? false)
    }

    private var localItems: [ConfigItem] { model.items(in: scope).filter(matches) }
    private var inheritedItems: [ConfigItem] { model.inheritedItems(for: scope).filter(matches) }
    private var allItems: [ConfigItem] { localItems + inheritedItems }

    var body: some View {
        let local = localItems.filter { $0.kind == kind }
        let inherited = inheritedItems.filter { $0.kind == kind }

        Page(description: description) {
            HStack(spacing: 10) {
                SearchBox(text: $search, prompt: tr("Search in {1}", model.title(for: scope)))
                Spacer()
                if kind != .instruction {
                    Button {
                        newItem = NewItemRequest(draft: NewItemDraft(kind: kind), scope: scope)
                    } label: {
                        Label(tr("New…"), systemImage: "plus")
                    }
                    .buttonStyle(.soft)
                }
                Button {
                    importing = true
                } label: {
                    Label(tr("Import…"), systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.gradient)
                .controlSize(.large)
                .help(tr("Copy {1} here from other projects or from global", kind.lowercasedPlural))
                RoundIconButton(systemImage: "arrow.clockwise", help: tr("Refresh (⌘R)"),
                                spinning: model.scanning.contains(scope)) {
                    model.rescan(scope)
                    if !scope.isGlobal { model.rescan(.global) }
                }
            }
        } content: {
            if result == nil {
                ProgressView(tr("Scanning…"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
            } else {
                toolTiles

                HStack(spacing: 12) {
                    SegmentedPills(
                        selection: $kind, options: ItemKind.allCases, label: \.shortName,
                        count: { kind in allItems.filter { $0.kind == kind }.count }
                    )
                    Spacer()
                    if scope.isGlobal || kind == .skill, model.builtInCount > 0 {
                        Toggle(tr("Show the {1} skills built into the tools", String(model.builtInCount)),
                               isOn: Binding(get: { model.showBuiltIns }, set: { model.showBuiltIns = $0 }))
                            .toggleStyle(.checkbox)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                ItemGroupCard(
                    title: scope.isGlobal ? tr("Global items") : tr("In this project"),
                    emptyText: scope.isGlobal
                        ? tr("No global {1}.", kind.lowercasedPlural)
                        : tr("No {1} in the project folder. Use “Import…” to copy some from another project or from global.", kind.lowercasedPlural),
                    kind: kind, items: local, tools: tools, focusTool: focusTool,
                    overrideBadge: { item in
                        inherited.contains { $0.name == item.name } ? tr("overrides global") : nil
                    },
                    onCopy: startCopy
                )

                if !scope.isGlobal {
                    ItemGroupCard(
                        title: tr("Inherited from global"),
                        emptyText: tr("No global items of this kind."),
                        kind: kind, items: inherited, tools: tools, focusTool: focusTool,
                        overrideBadge: { item in
                            local.contains { $0.name == item.name } ? tr("overridden by project") : nil
                        },
                        onCopy: startCopy
                    )
                }
            }
        }
        .pageHeader(model.title(for: scope)) {
            Button {
                model.push(.paths(scope))
            } label: {
                Label(tr("Paths"), systemImage: "folder.badge.gearshape")
            }
            .buttonStyle(.soft)
            .help(tr("Where each tool reads in {1}", model.title(for: scope)))
            if let memory = model.memoryFolder(for: scope) {
                Button {
                    model.push(.memory(memory.id))
                } label: {
                    Label(tr("Memory · {1}", String(memory.entries.count)), systemImage: "brain.head.profile")
                }
                .buttonStyle(.soft(Color(hex: 0xEC4899)))
                .help(tr("What Claude Code remembers about this project"))
            }
            if let project = model.project(for: scope) {
                Menu {
                    Button(tr("Show in Finder")) { model.reveal(project.url) }
                    Button(tr("Rename…")) {
                        newName = project.name
                        renaming = true
                    }
                    Divider()
                    Button(tr("Remove from List"), role: .destructive) {
                        model.removeProject(project)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .card(cornerRadius: 14)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
        }
        .sheet(item: $copyRequest) { CopySheet(request: $0) }
        .sheet(item: $newItem) { NewItemSheet(request: $0) }
        .sheet(isPresented: $importing) {
            ImportSheet(scope: scope, kind: kind)
        }
        .sheet(isPresented: $renaming) {
            RenameSheet(name: $newName) {
                if let project = model.project(for: scope) {
                    model.renameProject(project, to: newName.trimmingCharacters(in: .whitespaces))
                }
                renaming = false
            } onCancel: {
                renaming = false
            }
        }
        .onAppear(perform: pickDefaultKind)
        .onChange(of: result?.date) { pickDefaultKind() }
    }

    private var description: String {
        guard let path = scope.projectPath else {
            return tr("User configuration, valid in every project · {1} items", String(result?.items.count ?? 0))
        }
        let own = result?.items.count ?? 0
        let inherited = model.inheritedItems(for: scope).count
        return tr("{1} · {2} own · {3} inherited from global", model.abbreviate(path), String(own), String(inherited))
    }

    /// One tile per tool: how many items of the chosen kind it sees. Clicking highlights only what it sees.
    private var toolTiles: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
            ForEach(tools) { tool in
                let seen = allItems.filter { $0.readers.contains(tool) }
                let ofKind = seen.filter { $0.kind == kind }.count
                let instructions = seen.filter { $0.kind == .instruction }.map(\.name)
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        focusTool = focusTool == tool ? nil : tool
                    }
                } label: {
                    StatTile(
                        value: "\(ofKind)", label: tool.displayName,
                        caption: "\(kind.lowercasedPlural) · " + (instructions.isEmpty ? tr("no instructions file") : instructions.joined(separator: ", ")),
                        tint: Theme.color(tool), isSelected: focusTool == tool
                    ) {
                        ToolGlyph(tool: tool, size: 24)
                    }
                }
                .buttonStyle(.plain)
                .help(focusTool == tool ? tr("Show all") : tr("Highlight only what {1} sees", tool.displayName))
            }
        }
    }

    private func pickDefaultKind() {
        guard !didPickKind, result != nil else { return }
        didPickKind = true
        let order: [ItemKind] = [.skill, .mcp, .rule, .instruction, .agent, .command]
        if let first = order.first(where: { kind in allItems.contains { $0.kind == kind } }) {
            kind = first
        }
    }

    private func startCopy(_ item: ConfigItem, _ preset: CopyTarget?) {
        copyRequest = CopyRequest(item: item, preset: preset)
    }
}

// MARK: - Group of items with a column per tool

private let toolColumnWidth: CGFloat = 78

struct ItemGroupCard: View {
    @Environment(AppModel.self) private var model
    let title: String
    let emptyText: String
    let kind: ItemKind
    let items: [ConfigItem]
    let tools: [ToolID]
    let focusTool: ToolID?
    let overrideBadge: (ConfigItem) -> String?
    let onCopy: (ConfigItem, CopyTarget?) -> Void

    var body: some View {
        SectionCard("\(title) · \(items.count)") {
            if items.isEmpty {
                Text(emptyText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(16)
            } else {
                HStack(spacing: 0) {
                    Text(kind.singular)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    ForEach(tools) { tool in
                        HStack(spacing: 4) {
                            ToolGlyph(tool: tool, size: 14)
                            Text(tool.displayName)
                                .lineLimit(1)
                        }
                        .font(.caption.weight(focusTool == tool ? .semibold : .medium))
                        .foregroundStyle(focusTool == tool ? Theme.color(tool) : .secondary)
                        .frame(width: toolColumnWidth)
                        .opacity(focusTool == nil || focusTool == tool ? 1 : 0.4)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.primary.opacity(0.025))
                Divider()
                DividedForEach(items) { item in
                    ItemRow(item: item, tools: tools, focusTool: focusTool,
                            overrideBadge: overrideBadge(item), onCopy: onCopy)
                }
            }
        }
    }
}

private struct ItemRow: View {
    @Environment(AppModel.self) private var model
    let item: ConfigItem
    let tools: [ToolID]
    let focusTool: ToolID?
    let overrideBadge: String?
    let onCopy: (ConfigItem, CopyTarget?) -> Void
    @State private var preview: PreviewContent?
    @State private var runAgent: ConfigItem?

    var body: some View {
        let dimmed = focusTool.map { !item.readers.contains($0) } ?? false
        HStack(spacing: 0) {
            HStack(spacing: 12) {
                KindGlyph(kind: item.kind, size: 30)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.name)
                            .font(.callout.weight(.semibold))
                            .lineLimit(1)
                        if let overrideBadge {
                            Badge(text: overrideBadge, color: .orange, systemImage: "arrow.triangle.swap")
                        }
                        if item.isSymlink {
                            Badge(text: "link", color: .purple, systemImage: "link")
                        }
                        if let plugin = item.location.pluginName {
                            Badge(text: tr("plugin {1}", plugin), systemImage: "puzzlepiece.extension")
                        } else if item.location.readOnly {
                            Badge(text: "integrata", systemImage: "lock.fill")
                        } else if let label = item.location.label {
                            Badge(text: tr(label))
                        }
                    }
                    if let summary = item.summary, !summary.isEmpty {
                        Text(summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Text(item.location.displayPath(home: model.home))
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 10)
                if item.kind == .agent {
                    Button { runAgent = item } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Semantic.success)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .help(tr("Run…"))
                }
                PreviewButton { preview = .item(item, model: model) }
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.trailing, 8)
            }
            .contentShape(Rectangle())
            .onTapGesture { model.push(.item(item.id)) }

            ForEach(tools) { tool in
                ToolCell(item: item, tool: tool, onCopy: onCopy)
                    .frame(width: toolColumnWidth)
                    .opacity(focusTool == nil || focusTool == tool ? 1 : 0.35)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .opacity(dimmed ? 0.4 : 1)
        .hoverHighlight()
        .contextMenu {
            Button(tr("Open Details")) { model.push(.item(item.id)) }
            Button(tr("Preview")) { preview = .item(item, model: model) }
            if item.kind == .agent {
                Button(tr("Run…")) { runAgent = item }
            }
            Button(tr("Copy to…")) { onCopy(item, nil) }
            Divider()
            Button(tr("Show in Finder")) { model.reveal(item.fileURL) }
            Button(tr("Open in Editor")) { model.open(item) }
        }
        .previewSheet($preview)
        .sheet(item: $runAgent) { RunAgentSheet(item: $0) }
    }
}
