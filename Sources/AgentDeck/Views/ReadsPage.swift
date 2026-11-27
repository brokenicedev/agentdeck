import AgentDeckKit
import SwiftUI

private enum ReadsFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case active = "Enabled"
    case compat = "Compatibility"
    case custom = "Custom"

    var id: String { rawValue }
}

private enum RuleApplication: Hashable {
    case global
    case allProjects
    case selectedProjects
}

/// Where each tool looks on disk (native, compatibility, custom paths).
struct ReadsPage: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var filter: ReadsFilter = .all
    @State private var creating = false

    var body: some View {
        let all = Catalog.allRules(state: model.state)
        Page(description: tr("Folders and files AgentDeck checks for each tool. Toggle compatibility paths or add custom scan paths. Global items are managed from the Global page and Tools.")) {
            HStack(spacing: 10) {
                SearchBox(text: $search, prompt: tr("Search paths"))
                Spacer()
                SegmentedPills(selection: $filter, options: ReadsFilter.allCases, label: { tr($0.rawValue) })
                Button {
                    creating = true
                } label: {
                    Label(tr("Add scan path"), systemImage: "plus")
                }
                .buttonStyle(.gradient)
                .controlSize(.large)
            }
        } content: {
            ForEach(ToolID.allCases) { tool in
                let rows = all.filter { entry in
                    entry.rule.tool == tool && matches(entry)
                }
                if !rows.isEmpty {
                    SectionCard(tool.displayName + (model.installed.contains(tool) ? "" : tr(" · not installed"))) {
                        ForEach(Array(rows.enumerated()), id: \.element.rule.id) { index, entry in
                            if index > 0 { Divider().padding(.leading, 16) }
                            RuleRow(rule: entry.rule, enabled: entry.enabled)
                        }
                    }
                }
            }
        }
        .pageHeader(tr("Scan paths"))
        .sheet(isPresented: $creating) {
            NewReadSheet()
        }
    }

    private func matches(_ entry: (rule: ReadRule, enabled: Bool)) -> Bool {
        let query = search.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty, !entry.rule.path.localizedCaseInsensitiveContains(query) { return false }
        switch filter {
        case .all: return true
        case .active: return entry.enabled
        case .compat: return entry.rule.origin == .compat
        case .custom: return entry.rule.origin == .custom
        }
    }
}

private struct RuleRow: View {
    @Environment(AppModel.self) private var model
    let rule: ReadRule
    let enabled: Bool

    var body: some View {
        HStack(spacing: 12) {
            KindGlyph(kind: rule.kind, size: 28)
                .opacity(enabled ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 3) {
                Text(rule.path + (rule.keyPath.isEmpty ? "" : " › " + rule.keyPath.map { $0 == "$PROJECT" ? tr("‹project›") : $0 }.joined(separator: ".")))
                    .font(.callout.monospaced().weight(.medium))
                    .foregroundStyle(enabled ? .primary : .secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 6) {
                    Text(rule.kind.displayName)
                    Text("·")
                    Text(rule.scopeSummary { path in
                        model.projects.first(where: { $0.path == path })?.name ?? (path as NSString).lastPathComponent
                    })
                    if let label = rule.label {
                        Text("·")
                        Text(tr(label))
                    }
                    if rule.readOnly {
                        Text("·")
                        Text(tr("read-only"))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if rule.origin != .native {
                Chip(text: rule.origin.displayName, color: rule.origin == .custom ? .purple : .orange)
            }
            if rule.origin == .custom {
                Button(role: .destructive) {
                    model.removeCustomRule(rule)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help(tr("Delete"))
            }
            Toggle("", isOn: Binding(get: { enabled }, set: { model.setRule(rule, enabled: $0) }))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

private struct NewReadSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var tool: ToolID = .cursor
    @State private var application: RuleApplication = .allProjects
    @State private var selectedProjectPaths: Set<String> = []
    @State private var kind: ItemKind = .skill
    @State private var path = ""

    private var ruleScope: RuleScope { application == .global ? .global : .project }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("Add scan path")).font(.title3.weight(.bold))
                Text(tr("Tell AgentDeck to check an extra path for a tool, so items show up in “who sees it”. This does not change the tool's own settings."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                formRow(tr("Tools")) {
                    SegmentedPills(selection: $tool, options: ToolID.allCases, label: \.displayName)
                }
                Divider().padding(.leading, 18)
                formRow(tr("Scope")) {
                    SegmentedPills(selection: $application,
                                   options: [RuleApplication.global, .allProjects, .selectedProjects],
                                   label: { option in
                        switch option {
                        case .global: tr("Global")
                        case .allProjects: tr("Every project")
                        case .selectedProjects: tr("Selected projects")
                        }
                    })
                }
                if application == .selectedProjects {
                    Divider().padding(.leading, 18)
                    VStack(alignment: .leading, spacing: 8) {
                        if model.projects.isEmpty {
                            Text(tr("Add projects first to limit a scan path."))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                        } else {
                            ForEach(model.projects) { project in
                                Toggle(isOn: Binding(
                                    get: { selectedProjectPaths.contains(project.path) },
                                    set: { on in
                                        if on { selectedProjectPaths.insert(project.path) }
                                        else { selectedProjectPaths.remove(project.path) }
                                    }
                                )) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(project.name)
                                        Text(model.abbreviate(project.path))
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 6)
                            }
                        }
                    }
                }
                Divider().padding(.leading, 18)
                formRow(tr("Kind")) {
                    Picker(tr("Kind"), selection: $kind) {
                        ForEach(ItemKind.allCases) { Text($0.displayName).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                Divider().padding(.leading, 18)
                formRow(tr("Path")) {
                    TextField(ruleScope == .project ? ".claude/rules" : "~/.claude/rules", text: $path)
                        .font(.body.monospaced())
                        .glassField()
                        .frame(width: 260)
                }
            }
            .padding(.vertical, 6)
            .card()

            Text(tr("Example: Cursor · Selected projects · Skills · .claude/skills scans that folder only in the projects you pick."))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Spacer()
                Button(tr("Cancel")) { dismiss() }
                    .buttonStyle(.soft(.secondary))
                    .keyboardShortcut(.cancelAction)
                Button(tr("Add")) {
                    if add() { dismiss() }
                }
                .buttonStyle(.gradient)
                .keyboardShortcut(.defaultAction)
                .disabled(!canAdd)
            }
        }
        .padding(22)
        .frame(width: 640)
        .background(AppBackground())
    }

    private var canAdd: Bool {
        guard !path.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        if application == .selectedProjects {
            return !selectedProjectPaths.isEmpty
        }
        return true
    }

    private func formRow<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            Text(title).font(.callout.weight(.semibold))
            Spacer()
            control()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
    }

    private func add() -> Bool {
        var path = path.trimmingCharacters(in: .whitespaces)
        if application == .global, !path.hasPrefix("~/"), !path.hasPrefix("/") {
            path = "~/" + path
        }
        let (format, keyPath) = Catalog.inferredFormat(kind: kind, path: path)
        let projectPaths: [String]? = switch application {
        case .global, .allProjects: nil
        case .selectedProjects: Array(selectedProjectPaths)
        }
        return model.addCustomRule(ReadRule(
            tool: tool, kind: kind, scope: ruleScope, path: path, format: format, keyPath: keyPath,
            origin: .custom, isCopyTarget: false, projectPaths: projectPaths
        ))
    }
}