import AgentDeckKit
import SwiftUI

struct OverviewPage: View {
    @Environment(AppModel.self) private var model

    private func presenceDetail(_ presence: ToolPresence, count: Int) -> String {
        switch presence {
        case .installed: tr("Installed · {1} global items", String(count))
        case .configOnly: tr("Only its files are left · app or CLI not found")
        case .absent: tr("Not found on this Mac")
        }
    }

    var body: some View {
        Page(description: tr("{1} · {2} tools detected · {3} projects", greeting, String(model.installed.count), String(model.projects.count))) {
            HStack(spacing: 10) {
                Spacer()
                Button {
                    model.presentAddProject()
                } label: {
                    Label(tr("Add Project"), systemImage: "plus")
                }
                .buttonStyle(.gradient)
                RoundIconButton(systemImage: "arrow.clockwise", help: tr("Refresh (⌘R)"),
                                spinning: !model.scanning.isEmpty) {
                    model.rescanAll()
                }
            }
        } content: {
            tiles

            SectionCard(tr("Tools")) {
                Button(tr("Manage")) { model.navigate(.tools) }
                    .buttonStyle(.soft)
            } content: {
                DividedForEach(ToolID.allCases) { tool in
                    let presence = model.presence(of: tool)
                    let count = model.items(in: .global).filter { $0.readers.contains(tool) }.count
                    HStack(spacing: 0) {
                        ToolGlyph(tool: tool, size: 26)
                            .padding(.leading, 18)
                            .saturation(presence == .installed ? 1 : 0)
                        CheckRow(
                            title: tool.displayName,
                            detail: presenceDetail(presence, count: count),
                            status: presence == .installed ? .ok : presence == .configOnly ? .warning : .neutral
                        )
                    }
                }
            }

            SectionCard(tr("Projects")) {
                Button(tr("See all")) { model.navigate(.projects) }
                    .buttonStyle(.soft)
            } content: {
                if model.projects.isEmpty {
                    HStack {
                        Text(tr("No projects. Add your project folders to manage their skills, rules and MCP servers."))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(tr("Add Project")) { model.presentAddProject() }
                            .buttonStyle(.soft)
                    }
                    .padding(16)
                } else {
                    DividedForEach(Array(model.projects.prefix(6))) { project in
                        ProjectListRow(project: project)
                    }
                }
            }
        }
        .pageHeader(tr("Overview"))
    }

    private var tiles: some View {
        let skills = model.library(.skill)
        let servers = model.library(.mcp)
        let rules = model.library(.rule)
        let configured = model.projects.filter { !(model.results[$0.scope]?.items.isEmpty ?? true) }.count
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 14)], spacing: 14) {
            tile(.tools, StatTile(systemImage: "wrench.and.screwdriver", tint: Theme.accent,
                                  value: "\(model.installed.count)", total: "/\(ToolID.allCases.count)",
                                  label: tr("Tools"), caption: tr("detected on this Mac")))
            tile(.library(.skill), StatTile(systemImage: Theme.symbol(.skill), tint: Theme.color(.skill),
                                            value: "\(skills.count)", label: tr("Skills"),
                                            caption: tr("in {1} locations", String(skills.reduce(0) { $0 + $1.items.count }))))
            tile(.library(.mcp), StatTile(systemImage: Theme.symbol(.mcp), tint: Theme.color(.mcp),
                                          value: "\(servers.count)", label: tr("MCP Servers"),
                                          caption: tr("in {1} configurations", String(servers.reduce(0) { $0 + $1.items.count }))))
            tile(.library(.rule), StatTile(systemImage: Theme.symbol(.rule), tint: Theme.color(.rule),
                                           value: "\(rules.count)", label: "Rules",
                                           caption: rules.isEmpty ? "nessuna" : tr("in projects and global")))
            tile(.projects, StatTile(systemImage: "folder", tint: Color(hex: 0x4BAC39),
                                     value: "\(model.projects.count)", label: tr("Projects"),
                                     caption: tr("{1} with their own configuration", String(configured))))
        }
    }

    private func tile(_ destination: SidebarItem, _ content: some View) -> some View {
        Button {
            model.navigate(destination)
        } label: {
            content
        }
        .buttonStyle(.plain)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<13: return tr("Good morning")
        case 13..<18: return tr("Good afternoon")
        default: return tr("Good evening")
        }
    }
}

/// Compact project row (overview).
struct ProjectListRow: View {
    @Environment(AppModel.self) private var model
    let project: Project

    var body: some View {
        Button {
            model.navigate(.projects, then: .project(project.id))
        } label: {
            HStack(spacing: 12) {
                ProjectIcon(project: project, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(project.name).font(.callout.weight(.semibold))
                    Text(model.abbreviate(project.path))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                ProjectChips(project: project)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverHighlight()
    }
}

/// Summary chips of a project: "2 skills", "3 MCP", "CLAUDE.md"…
struct ProjectChips: View {
    @Environment(AppModel.self) private var model
    let project: Project

    var body: some View {
        HStack(spacing: 6) {
            if !FileManager.default.fileExists(atPath: project.path) {
                Chip(text: tr("folder not found"), systemImage: "exclamationmark.triangle.fill", color: .orange)
            } else if let result = model.results[project.scope] {
                let parts = [ItemKind.skill, .mcp, .rule, .agent, .command].compactMap { kind -> (ItemKind, Int)? in
                    let count = result.items(of: kind).count
                    return count > 0 ? (kind, count) : nil
                }
                if parts.isEmpty && result.items(of: .instruction).isEmpty {
                    Chip(text: tr("global only"))
                }
                ForEach(parts, id: \.0) { kind, count in
                    Chip(text: "\(count) \(kind.shortName.lowercased())", systemImage: Theme.symbol(kind))
                }
                ForEach(result.items(of: .instruction).prefix(2)) { item in
                    Chip(text: item.name, systemImage: "doc.text", color: Theme.color(.instruction))
                }
            } else {
                ProgressView().controlSize(.mini)
            }
        }
    }
}
