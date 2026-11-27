import AgentDeckKit
import SwiftUI

private enum ProjectFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case configured = "Configured"
    case globalOnly = "Global only"

    var id: String { rawValue }
}

struct ProjectsPage: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var filter: ProjectFilter = .all
    @State private var renaming: Project?
    @State private var newName = ""

    private var projects: [Project] {
        model.projects.filter { project in
            let query = search.trimmingCharacters(in: .whitespaces)
            if !query.isEmpty, !project.name.localizedCaseInsensitiveContains(query),
               !project.path.localizedCaseInsensitiveContains(query) {
                return false
            }
            let hasOwn = !(model.results[project.scope]?.items.isEmpty ?? true)
            switch filter {
            case .all: return true
            case .configured: return hasOwn
            case .globalOnly: return !hasOwn
            }
        }
    }

    var body: some View {
        Page(description: description) {
            HStack(spacing: 10) {
                SearchBox(text: $search, prompt: tr("Search projects"))
                Spacer()
                SegmentedPills(selection: $filter, options: ProjectFilter.allCases, label: { tr($0.rawValue) })
                Button {
                    model.presentAddProject()
                } label: {
                    Label(tr("Add Project"), systemImage: "plus")
                }
                .buttonStyle(.gradient)
                .controlSize(.large)
                RoundIconButton(systemImage: "arrow.clockwise", help: tr("Refresh (⌘R)"),
                                spinning: !model.scanning.isEmpty) {
                    model.rescanAll()
                }
            }
        } content: {
            if model.projects.isEmpty {
                emptyState
            } else if projects.isEmpty {
                Text(tr("No project matches the filters."))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 40)
                    .frame(maxWidth: .infinity)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14, alignment: .top)], spacing: 14) {
                    ForEach(projects) { project in
                        Button { model.push(Route.project(project.id)) } label: {
                            ProjectCard(project: project)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(tr("Show in Finder")) { model.reveal(project.url) }
                            Button(tr("Rename…")) {
                                newName = project.name
                                renaming = project
                            }
                            Divider()
                            Button(tr("Remove from List"), role: .destructive) { model.removeProject(project) }
                        }
                    }
                }
            }

            if !model.suggestions.isEmpty {
                SectionCard(tr("Suggested by Claude Code")) {
                    DividedForEach(model.suggestions.prefix(8).map(SuggestionItem.init)) { suggestion in
                        HStack(spacing: 12) {
                            Image(systemName: "folder")
                                .foregroundStyle(.secondary)
                                .frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(URL(fileURLWithPath: suggestion.path).lastPathComponent)
                                    .font(.callout.weight(.semibold))
                                Text(model.abbreviate(suggestion.path))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(tr("Add")) {
                                model.addProjects([URL(fileURLWithPath: suggestion.path)], open: false)
                            }
                            .buttonStyle(.soft)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }
                }
            }
        }
        .pageHeader(tr("Projects"))
        .dropDestination(for: URL.self) { urls, _ in
            model.addProjects(urls)
            return true
        }
        .sheet(item: $renaming) { project in
            RenameSheet(name: $newName) {
                model.renameProject(project, to: newName.trimmingCharacters(in: .whitespaces))
                renaming = nil
            } onCancel: {
                renaming = nil
            }
        }
    }

    private var description: String {
        let configured = model.projects.filter { !(model.results[$0.scope]?.items.isEmpty ?? true) }.count
        return tr("{1} projects · {2} with their own configuration · drop a folder here to add it", String(model.projects.count), String(configured))
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 40))
                .foregroundStyle(Theme.accent)
            Text(tr("Add your projects")).font(.title3.weight(.semibold))
            Text(tr("For each project you'll see which skills, rules and MCP servers every tool uses, including global ones."))
                .foregroundStyle(.secondary)
            Button(tr("Add Project…")) { model.presentAddProject() }
                .buttonStyle(.gradient)
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 50)
        .card()
    }
}

private struct SuggestionItem: Identifiable {
    let path: String
    var id: String { path }
}

/// Project card in the grid.
struct ProjectCard: View {
    @Environment(AppModel.self) private var model
    let project: Project
    @State private var hovering = false

    var body: some View {
        let result = model.results[project.scope]
        let tools = model.tools(for: project.scope).filter { tool in
            result?.items.contains { $0.readers.contains(tool) } ?? false
        }
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                ProjectIcon(project: project, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(project.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text(model.abbreviate(project.path))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 6)
                if model.scanning.contains(project.scope) {
                    ProgressView().controlSize(.small)
                } else {
                    ReaderBadges(readers: tools, size: 16)
                }
            }
            ProjectChips(project: project)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tint: hovering ? Theme.accent : nil)
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onHover { hovering = $0 }
    }
}

struct RenameSheet: View {
    @Binding var name: String
    let onCommit: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Rename project")).font(.headline)
            TextField(tr("Name"), text: $name)
                .glassField()
                .onSubmit(onCommit)
            HStack {
                Spacer()
                Button(tr("Cancel"), action: onCancel)
                    .buttonStyle(.soft(.secondary))
                    .keyboardShortcut(.cancelAction)
                Button(tr("Rename"), action: onCommit)
                    .buttonStyle(.gradient)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 320)
    }
}
