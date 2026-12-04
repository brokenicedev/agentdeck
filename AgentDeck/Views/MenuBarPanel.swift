import AgentDeckKit
import AppKit
import DeckDesign
import SwiftUI

/// Menu bar panel: tools, projects and quick actions, even with the window closed.
struct MenuBarPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var scheme
    @State private var confirmUndo = false

    var body: some View {
        let palette = model.palette(for: scheme)
        VStack(alignment: .leading, spacing: 14) {
            header

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: tr("Tools"))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(model.installed) { tool in
                        toolTile(tool)
                    }
                }
            }

            if !model.projects.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: tr("Projects"))
                    VStack(spacing: 0) {
                        ForEach(Array(model.projects.prefix(6).enumerated()), id: \.element.id) { index, project in
                            if index > 0 { Divider().padding(.leading, 44) }
                            projectRow(project)
                        }
                    }
                    .padding(.vertical, 4)
                    .card(cornerRadius: 12)
                }
            }

            undoSection

            HStack(spacing: 8) {
                Button {
                    show()
                    model.presentAddProject()
                } label: {
                    Label(tr("Add Project"), systemImage: "plus")
                }
                .buttonStyle(.soft)
                Spacer()
                SettingsLink {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.soft(.secondary))
                .help(tr("Settings"))
                Button {
                    model.guideTopic = .menuBar
                    openWindow(id: DeckGuide.windowID)
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Image(systemName: "questionmark")
                }
                .buttonStyle(.soft(.secondary))
                .help(tr("Help"))
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power")
                }
                .buttonStyle(.soft(.secondary))
                .help(tr("Quit AgentDeck"))
            }
        }
        .padding(16)
        .frame(width: 360)
        .id(model.language)
        .background(AppBackground())
        .tint(palette.accent)
    }

    private var header: some View {
        HStack(spacing: 10) {
            IconTile(systemImage: "rectangle.stack.fill", color: Theme.accent, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("AgentDeck").font(.headline)
                Text(tr("{1} tools · {2} projects · {3}", String(model.installed.count), String(model.projects.count), lastScanText))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            RoundIconButton(systemImage: "arrow.clockwise", help: tr("Refresh"), spinning: !model.scanning.isEmpty) {
                model.rescanAll()
            }
            Button(tr("Open")) { show() }
                .buttonStyle(.gradient)
        }
    }

    private func toolTile(_ tool: ToolID) -> some View {
        let items = model.items(in: .global).filter { $0.readers.contains(tool) }
        let skills = items.filter { $0.kind == .skill }.count
        let servers = items.filter { $0.kind == .mcp }.count
        return HStack(spacing: 8) {
            ToolGlyph(tool: tool, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(tool.displayName).font(.caption.weight(.semibold)).lineLimit(1)
                Text(tr("{1} skills · {2} MCP", String(skills), String(servers)))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(9)
        .card(cornerRadius: 10)
    }

    private func projectRow(_ project: Project) -> some View {
        Button {
            model.navigate(.projects, then: .project(project.id))
            show()
        } label: {
            HStack(spacing: 10) {
                ProjectIcon(project: project, size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(project.name).font(.callout.weight(.medium)).lineLimit(1)
                    Text(summary(project))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverHighlight()
    }

    /// Undoes the last change by restoring the latest backup, confirmed inside the panel.
    @ViewBuilder
    private var undoSection: some View {
        if let last = model.backupRecords.first(where: \.isRestorable) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Semantic.warning)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(tr("Last change")).font(.caption.weight(.semibold))
                        Text("\(last.label) · \(last.date.formatted(.relative(presentation: .named)))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if !confirmUndo {
                        Button(tr("Cancel")) { confirmUndo = true }
                            .buttonStyle(.soft(Semantic.warning))
                    }
                }
                if confirmUndo {
                    HStack {
                        Text(tr("Put the files back as they were?"))
                            .font(.caption)
                        Spacer()
                        Button("No") { confirmUndo = false }
                            .buttonStyle(.soft(.secondary))
                        Button(tr("Restore")) {
                            model.restore(last)
                            confirmUndo = false
                        }
                        .buttonStyle(.gradient(Semantic.dangerGradient))
                    }
                }
            }
            .padding(12)
            .card(cornerRadius: 12)
        }
    }

    private func summary(_ project: Project) -> String {
        guard let result = model.results[project.scope] else { return model.abbreviate(project.path) }
        let parts = [ItemKind.skill, .mcp, .rule, .instruction].compactMap { kind -> String? in
            let count = result.items(of: kind).count
            return count > 0 ? "\(count) \(kind.shortName.lowercased())" : nil
        }
        return parts.isEmpty ? tr("Global configuration only") : parts.joined(separator: " · ")
    }

    private var lastScanText: String {
        guard let date = model.lastFullScan else { return tr("never refreshed") }
        return date.formatted(.relative(presentation: .named))
    }

    /// Brings the main window to the front.
    private func show() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
