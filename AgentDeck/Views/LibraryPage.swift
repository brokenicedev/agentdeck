import AgentDeckKit
import SwiftUI

private enum LibraryFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case global = "Global"
    case projects = "In projects"
    case multiple = "In several places"

    var id: String { rawValue }
}

/// Every item of a kind, grouped by name, with where they are.
/// Useful to see where a skill is missing and copy it between projects.
struct LibraryPage: View {
    @Environment(AppModel.self) private var model
    let kind: ItemKind
    @State private var search = ""
    @State private var filter: LibraryFilter = .all
    @State private var newItem: NewItemRequest?

    private var entries: [LibraryEntry] {
        model.library(kind).filter { entry in
            let query = search.trimmingCharacters(in: .whitespaces)
            if !query.isEmpty, !entry.name.localizedCaseInsensitiveContains(query),
               !(entry.summary?.localizedCaseInsensitiveContains(query) ?? false) {
                return false
            }
            switch filter {
            case .all: return true
            case .global: return entry.items.contains { $0.location.scope.isGlobal }
            case .projects: return entry.items.contains { !$0.location.scope.isGlobal }
            case .multiple: return entry.items.count > 1
            }
        }
    }

    var body: some View {
        let all = model.library(kind)
        Page(description: tr("{1} {2} in {3} locations, across global and projects", String(all.count), kind.lowercasedPlural, String(all.reduce(0) { $0 + $1.items.count }))) {
            HStack(spacing: 10) {
                SearchBox(text: $search, prompt: tr("Search {1}", kind.lowercasedPlural))
                Spacer()
                SegmentedPills(selection: $filter, options: LibraryFilter.allCases, label: { tr($0.rawValue) })
                if kind != .instruction {
                    Button {
                        newItem = NewItemRequest(draft: NewItemDraft(kind: kind), scope: nil)
                    } label: {
                        Label(tr("New…"), systemImage: "plus")
                    }
                    .buttonStyle(.gradient)
                }
                RoundIconButton(systemImage: "arrow.clockwise", help: tr("Refresh (⌘R)"),
                                spinning: !model.scanning.isEmpty) {
                    model.rescanAll()
                }
            }
        } content: {
            if entries.isEmpty {
                VStack(spacing: 10) {
                    KindGlyph(kind: kind, size: 44)
                    Text(all.isEmpty ? tr("No {1}", kind.lowercasedPlural) : tr("No results"))
                        .font(.headline)
                    Text(all.isEmpty ? tr("None found, either globally or in the added projects.") : tr("Try a different search or filter."))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 50)
                .card()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14, alignment: .top)], spacing: 14) {
                    ForEach(entries) { entry in
                        if let first = entry.items.first {
                            LibraryCard(entry: entry)
                                .onTapGesture { model.push(Route.item(first.id)) }
                        }
                    }
                }
            }
        }
        .pageHeader(kind.displayName)
        .sheet(item: $newItem) { NewItemSheet(request: $0) }
    }
}

private struct LibraryCard: View {
    @Environment(AppModel.self) private var model
    let entry: LibraryEntry
    @State private var hovering = false
    @State private var preview: PreviewContent?
    @State private var runAgent: ConfigItem?

    var body: some View {
        let places = entry.items.map { model.title(for: $0.location.scope) }
        let unique = Array(NSOrderedSet(array: places)) as? [String] ?? places
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                KindGlyph(kind: entry.kind, size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text(entry.summary ?? tr("No description"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2, reservesSpace: true)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 6) {
                    ReaderBadges(readers: entry.readers, size: 16)
                    if let first = entry.items.first {
                        HStack(spacing: 2) {
                            if entry.kind == .agent {
                                Button { runAgent = first } label: {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Semantic.success)
                                        .frame(width: 24, height: 24)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.borderless)
                                .help(tr("Run…"))
                            }
                            PreviewButton { preview = .item(first, model: model) }
                        }
                    }
                }
            }
            HStack(spacing: 6) {
                ForEach(unique.prefix(3), id: \.self) { place in
                    Chip(text: place, systemImage: place == tr("Global") ? "globe" : "folder",
                         color: place == tr("Global") ? Theme.accent : .secondary)
                }
                if unique.count > 3 {
                    Chip(text: "+\(unique.count - 3)")
                }
                Spacer()
                if entry.items.count > 1 {
                    let variants = Set(entry.items.map { item in
                        entry.items.firstIndex { model.isSameContent($0, item) } ?? 0
                    }).count
                    Chip(text: variants > 1 ? tr("{1} different versions", String(variants)) : "copie identiche",
                         color: variants > 1 ? .orange : .green)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tint: hovering ? Theme.color(entry.kind) : nil)
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onHover { hovering = $0 }
        .previewSheet($preview)
        .sheet(item: $runAgent) { RunAgentSheet(item: $0) }
    }
}
