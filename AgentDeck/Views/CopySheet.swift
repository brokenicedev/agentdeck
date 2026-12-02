import AgentDeckKit
import SwiftUI

/// Copies an item to one or more scopes for a tool, previewing what will be written.
struct CopySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let request: CopyRequest

    @State private var selectedScopes: Set<Scope> = []
    @State private var tool: ToolID = .claudeCode
    @State private var resolution: ConflictResolution = .overwrite
    @State private var didSetDefaults = false
    @State private var preview: PreviewContent?

    private var item: ConfigItem { request.item }

    private var scopes: [(scope: Scope, title: String)] {
        [(Scope.global, tr("Global"))] + model.projects.map { ($0.scope, $0.name) }
    }

    private var plans: [CopyPlan] {
        scopes.map(\.scope).filter(selectedScopes.contains).map { scope in
            model.plan(item, to: CopyTarget(scope: scope, tool: tool))
        }
    }

    var body: some View {
        let plans = plans
        let actionable = plans.filter { plan in
            plan.status == .new || (plan.status == .conflict && resolution != .skip)
        }
        let hasConflicts = plans.contains { $0.status == .conflict }

        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                KindGlyph(kind: item.kind, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Copy “{1}”", item.name)).font(.title3.weight(.bold))
                    Text(tr("{1} from {2}", item.kind.singular, item.location.displayPath(home: model.home)))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                PreviewButton { preview = .item(item, model: model) }
            }

            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: tr("Destinations"))
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(scopes, id: \.scope) { entry in
                                Toggle(isOn: binding(for: entry.scope)) {
                                    HStack(spacing: 6) {
                                        if let project = model.project(for: entry.scope) {
                                            ProjectIcon(project: project, size: 16)
                                        } else {
                                            Image(systemName: "globe").foregroundStyle(Theme.accent)
                                        }
                                        Text(entry.title)
                                        if entry.scope == item.location.scope {
                                            Text(tr("(source)")).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .toggleStyle(.checkbox)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                    }
                    .frame(height: 170)
                    .card()
                    HStack {
                        Button(tr("All projects")) {
                            selectedScopes = Set(model.projects.map(\.scope).filter { $0 != item.location.scope })
                        }
                        Button(tr("None")) { selectedScopes = [] }
                    }
                    .buttonStyle(.soft)
                    .font(.caption)
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: tr("For tool"))
                    ToolChooser(selection: $tool, tools: model.targetTools(for: item.kind))
                    Text(tr("Destination and format depend on the tool: conversions are shown in the preview."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ClaudeDesktopSkillNote(kind: item.kind)
                }
                .frame(width: 210)
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: tr("Preview"))
                if plans.isEmpty {
                    Text(tr("Select at least one destination."))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .card()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                                if index > 0 { Divider() }
                                PlanRow(plan: plan, title: title(for: plan.target.scope))
                            }
                        }
                    }
                    .frame(maxHeight: 230)
                    .card()
                }
            }

            if hasConflicts {
                HStack {
                    Text(tr("If it already exists:"))
                    SegmentedPills(
                        selection: $resolution,
                        options: plans.contains(where: \.supportsAppend) ? [.overwrite, .append, .skip] : [.overwrite, .skip],
                        label: { $0 == .overwrite ? tr("Overwrite") : $0 == .append ? tr("Append") : tr("Skip") }
                    )
                }
                .font(.callout)
            }

            HStack {
                Label(tr("A backup is saved before every change"), systemImage: "clock.arrow.circlepath")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(tr("Cancel")) { dismiss() }
                    .buttonStyle(.soft(.secondary))
                    .keyboardShortcut(.cancelAction)
                Button(actionable.count > 1 ? tr("Copy ({1})", String(actionable.count)) : "Copia") {
                    model.apply(plans, resolution: resolution)
                    dismiss()
                }
                .buttonStyle(.gradient)
                .keyboardShortcut(.defaultAction)
                .disabled(actionable.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 680)
        .previewSheet($preview)
        .background(AppBackground())
        .onAppear(perform: setDefaults)
    }

    private func setDefaults() {
        guard !didSetDefaults else { return }
        didSetDefaults = true
        if let preset = request.preset {
            tool = preset.tool
            selectedScopes = [preset.scope]
        } else {
            // Default: same tool, no destination (the user chooses where).
            let available = model.targetTools(for: item.kind)
            tool = available.contains(item.location.owner) ? item.location.owner : (available.first ?? .claudeCode)
        }
    }

    private func binding(for scope: Scope) -> Binding<Bool> {
        Binding {
            selectedScopes.contains(scope)
        } set: { isOn in
            if isOn { selectedScopes.insert(scope) } else { selectedScopes.remove(scope) }
        }
    }

    private func title(for scope: Scope) -> String {
        scopes.first { $0.scope == scope }?.title ?? scope.id
    }
}

struct PlanRow: View {
    @Environment(AppModel.self) private var model
    let plan: CopyPlan
    let title: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: plan.status.symbol)
                .foregroundStyle(plan.status.color)
                .font(.title3)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).fontWeight(.semibold)
                    Badge(text: plan.status.label, color: plan.status.color)
                }
                if let url = plan.destinationURL {
                    Text(displayPath(url))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if case .blocked(let reason) = plan.status, !reason.isEmpty {
                    Text(reason).font(.caption).foregroundStyle(.red)
                }
                ForEach(plan.notes, id: \.self) { note in
                    Label(note, systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(plan.warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private func displayPath(_ url: URL) -> String {
        if let destination = plan.destination, destination.format == .mcpJSON || destination.format == .mcpTOML {
            return destination.displayPath(home: model.home)
        }
        let path = url.path
        if let root = plan.target.scope.projectPath, path.hasPrefix(root + "/") {
            return String(path.dropFirst(root.count + 1))
        }
        let home = model.home.path
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }
}
