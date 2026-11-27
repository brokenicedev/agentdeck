import AgentDeckKit
import SwiftUI

private enum ReadsFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case active = "Enabled"
    case compat = "Compatibility"
    case custom = "Custom"

    var id: String { rawValue }
}

/// "Who reads what": paths read by each tool, with compatibility and custom reads.
struct ReadsPage: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var filter: ReadsFilter = .all
    @State private var creating = false

    var body: some View {
        let all = Catalog.allRules(state: model.state)
        Page(description: tr("Where each tool looks for its configuration. Enable the compatibility reads you configured (e.g. Cursor reading .claude/skills) or add new ones.")) {
            HStack(spacing: 10) {
                SearchBox(text: $search, prompt: tr("Search paths"))
                Spacer()
                SegmentedPills(selection: $filter, options: ReadsFilter.allCases, label: { tr($0.rawValue) })
                Button {
                    creating = true
                } label: {
                    Label(tr("New Read"), systemImage: "plus")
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
        .pageHeader(tr("Reads"))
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
                    Text(rule.scope == .global ? tr("global") : tr("in every project"))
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
    @State private var scope: RuleScope = .project
    @State private var kind: ItemKind = .skill
    @State private var path = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("New Read")).font(.title3.weight(.bold))
                Text(tr("Tell AgentDeck that a tool also reads another path, so it shows up in “who sees it”."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                formRow(tr("Tools")) {
                    SegmentedPills(selection: $tool, options: ToolID.allCases, label: \.displayName)
                }
                Divider().padding(.leading, 18)
                formRow(tr("Scope")) {
                    SegmentedPills(selection: $scope, options: [RuleScope.project, .global],
                                   label: { $0 == .project ? tr("In every project") : tr("Global") })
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
                    TextField(scope == .project ? ".claude/rules" : "~/.claude/rules", text: $path)
                        .font(.body.monospaced())
                        .glassField()
                        .frame(width: 260)
                }
            }
            .padding(.vertical, 6)
            .card()

            Text(tr("Example: Cursor · In every project · Skills · .claude/skills means “Cursor reads skills from the .claude/skills folder of every project”."))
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
                .disabled(path.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 640)
        .background(AppBackground())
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
        if scope == .global, !path.hasPrefix("~/"), !path.hasPrefix("/") {
            path = "~/" + path
        }
        let (format, keyPath) = Catalog.inferredFormat(kind: kind, path: path)
        return model.addCustomRule(ReadRule(
            tool: tool, kind: kind, scope: scope, path: path, format: format, keyPath: keyPath,
            origin: .custom, isCopyTarget: false
        ))
    }
}
