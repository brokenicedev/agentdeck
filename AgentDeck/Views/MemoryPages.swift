import AgentDeckKit
import SwiftUI

/// Claude Code's auto memory: what it remembers for each project.
struct MemoryPage: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""

    private var folders: [MemoryFolder] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return model.memoryFolders.filter { folder in
            query.isEmpty || model.memoryTitle(folder).localizedCaseInsensitiveContains(query)
                || folder.entries.contains { $0.name.localizedCaseInsensitiveContains(query) }
        }
    }

    var body: some View {
        let total = model.memoryFolders.reduce(0) { $0 + $1.entries.count }
        Page(description: tr("What Claude Code remembers between sessions: {1} memories in {2} projects. Fixed instructions (CLAUDE.md) are in the Instructions section.", String(total), String(model.memoryFolders.count))) {
            HStack(spacing: 10) {
                SearchBox(text: $search, prompt: tr("Search memories"))
                Spacer()
                RoundIconButton(systemImage: "arrow.clockwise", help: tr("Refresh")) {
                    model.refreshMemory()
                }
            }
        } content: {
            if folders.isEmpty {
                VStack(spacing: 10) {
                    IconTile(systemImage: "brain.head.profile", color: Color(hex: 0xEC4899), size: 44)
                    Text(model.memoryFolders.isEmpty ? tr("No memory") : tr("No results")).font(.headline)
                    Text(tr("Claude Code saves here what it learns about your projects."))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 50)
                .card()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14, alignment: .top)], spacing: 14) {
                    ForEach(folders) { folder in
                        Button { model.push(Route.memory(folder.id)) } label: {
                            MemoryFolderCard(folder: folder)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .pageHeader(tr("Memory"))
    }
}

private struct MemoryFolderCard: View {
    @Environment(AppModel.self) private var model
    let folder: MemoryFolder
    @State private var hovering = false

    var body: some View {
        let types = Dictionary(grouping: folder.entries, by: { $0.type ?? "altro" })
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                if let path = folder.projectPath, let project = model.projects.first(where: { $0.path == path }) {
                    ProjectIcon(project: project, size: 36)
                } else {
                    IconTile(systemImage: "folder", color: .gray, size: 36)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.memoryTitle(folder)).font(.headline).lineLimit(1)
                    Text(folder.projectPath.map(model.abbreviate) ?? tr("Project not added · {1}", folder.slug))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Text("\(folder.entries.count)")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
            }
            HStack(alignment: .center, spacing: 6) {
                if types.isEmpty {
                    Chip(text: tr("No memories yet"))
                } else {
                    ForEach(types.keys.sorted(), id: \.self) { type in
                        Chip(text: "\(types[type]?.count ?? 0) \(type)", color: MemoryTypeStyle.color(type))
                    }
                }
                Spacer(minLength: 8)
                Group {
                    if let date = folder.lastModified {
                        Text(date, style: .relative)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(minWidth: 52, minHeight: 16, alignment: .trailing)
            }
            .frame(minHeight: 26)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
        .card(tint: hovering ? Color(hex: 0xEC4899) : nil)
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onHover { hovering = $0 }
    }
}

enum MemoryTypeStyle {
    static func color(_ type: String?) -> Color {
        switch type {
        case "user": Color(hex: 0x3B82F6)
        case "feedback": Color(hex: 0xF59E0B)
        case "project": Color(hex: 0x22C55E)
        case "reference": Color(hex: 0x8B5CF6)
        default: .secondary
        }
    }

    static func symbol(_ type: String?) -> String {
        switch type {
        case "user": "person.fill"
        case "feedback": "bubble.left.fill"
        case "project": "folder.fill"
        case "reference": "link"
        default: "doc.fill"
        }
    }
}

/// A project's memories: read, edit, delete.
struct MemoryDetailPage: View {
    @Environment(AppModel.self) private var model
    let folderID: String
    @State private var expanded: String?
    @State private var drafts: [String: String] = [:]
    @State private var confirmClear = false
    @State private var deleting: MemoryEntry?

    var body: some View {
        if let folder = model.memoryFolder(id: folderID) {
            content(folder)
                .pageHeader(tr("Memory · {1}", model.memoryTitle(folder)))
        } else {
            ContentUnavailableView(tr("Memory cleared"), systemImage: "brain",
                                   description: Text(tr("This memory no longer exists. You can recover it from Settings › Backups.")))
        }
    }

    private func content(_ folder: MemoryFolder) -> some View {
        Page(description: model.abbreviate(folder.url.path)) {
            HStack(spacing: 10) {
                Spacer()
                Button {
                    model.reveal(folder.url)
                } label: {
                    Label(tr("Show in Finder"), systemImage: "folder")
                }
                .buttonStyle(.soft)
                Button {
                    confirmClear = true
                } label: {
                    Label(tr("Clear Memory…"), systemImage: "trash")
                }
                .buttonStyle(.soft(Semantic.danger))
            }
        } content: {
            if let index = folder.index {
                SectionCard(tr("Index · MEMORY.md")) {
                    Text(tr("Loaded in every session"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } content: {
                    editor(id: "index", url: folder.url.appending(path: ClaudeMemory.indexName), text: index)
                }
            }

            SectionCard(tr("Memories · {1}", String(folder.entries.count))) {
                ForEach(Array(folder.entries.enumerated()), id: \.element.id) { offset, entry in
                    if offset > 0 { Divider().padding(.leading, 18) }
                    VStack(alignment: .leading, spacing: 0) {
                        Button {
                            withAnimation(.easeOut(duration: 0.15)) {
                                expanded = expanded == entry.id ? nil : entry.id
                            }
                        } label: {
                            HStack(spacing: 13) {
                                Image(systemName: MemoryTypeStyle.symbol(entry.type))
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(Circle().fill(MemoryTypeStyle.color(entry.type)))
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(entry.name).font(.callout.weight(.semibold))
                                        if let type = entry.type {
                                            Chip(text: type, color: MemoryTypeStyle.color(type))
                                        }
                                    }
                                    if let summary = entry.summary {
                                        Text(summary)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                                Spacer()
                                Image(systemName: expanded == entry.id ? "chevron.up" : "chevron.down")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, model.density.rowPadding)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .hoverHighlight()

                        if expanded == entry.id {
                            editor(id: entry.id, url: entry.url, text: entry.text, deletable: entry)
                        }
                    }
                }
            }
        }
        .confirmationDialog(tr("Clear the memory of {1}?", model.memoryTitle(folder)),
                            isPresented: $confirmClear, titleVisibility: .visible) {
            Button(tr("Clear"), role: .destructive) {
                model.clearMemory(folder)
                model.path.removeLast()
            }
        } message: {
            Text(tr("Claude Code will forget {1} memories about this project. A backup is saved.", String(folder.entries.count)))
        }
        .confirmationDialog(tr("Delete the memory “{1}”?", deleting?.name ?? ""),
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button(tr("Delete"), role: .destructive) {
                if let deleting { model.deleteMemory(deleting) }
                deleting = nil
            }
        }
    }

    /// Text editor with Save/Delete.
    private func editor(id: String, url: URL, text: String, deletable: MemoryEntry? = nil) -> some View {
        let draft = Binding(get: { drafts[id] ?? text }, set: { drafts[id] = $0 })
        let changed = (drafts[id] ?? text) != text
        return VStack(alignment: .trailing, spacing: 10) {
            TextEditor(text: draft)
                .font(.system(.callout, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: 140, maxHeight: 360)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.04)))
            HStack {
                if let deletable {
                    Button {
                        deleting = deletable
                    } label: {
                        Label(tr("Delete"), systemImage: "trash")
                    }
                    .buttonStyle(.soft(Semantic.danger))
                }
                Spacer()
                if changed {
                    Button(tr("Discard changes")) { drafts[id] = nil }
                        .buttonStyle(.soft(.secondary))
                }
                Button(tr("Save")) {
                    model.saveMemory(drafts[id] ?? text, to: url)
                    drafts[id] = nil
                }
                .buttonStyle(.gradient)
                .disabled(!changed)
            }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
        .padding(.top, 4)
    }
}
