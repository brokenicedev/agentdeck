import AgentDeckKit
import SwiftUI

/// Copy *into* a scope: pick items from other projects or from global and bring them here.
struct ImportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let scope: Scope
    @State var kind: ItemKind

    @State private var selected: Set<String> = []
    @State private var tool: ToolID = .claudeCode
    @State private var resolution: ConflictResolution = .overwrite
    @State private var search = ""
    @State private var preview: PreviewContent?

    init(scope: Scope, kind: ItemKind) {
        self.scope = scope
        _kind = State(initialValue: kind)
    }

    /// Sources: every other scope, with its items of the chosen kind.
    private var sources: [(scope: Scope, items: [ConfigItem])] {
        model.allScopes.filter { $0 != scope }.compactMap { source in
            let items = (model.results[source]?.items ?? []).filter { item in
                item.kind == kind && !item.location.readOnly
                    && (search.isEmpty || item.name.localizedCaseInsensitiveContains(search))
            }
            return items.isEmpty ? nil : (source, items)
        }
    }

    private var plans: [CopyPlan] {
        model.allItems.filter { selected.contains($0.id) }.map { item in
            model.plan(item, to: CopyTarget(scope: scope, tool: tool))
        }
    }

    var body: some View {
        let plans = plans
        let actionable = plans.filter { $0.status == .new || ($0.status == .conflict && resolution != .skip) }

        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "square.and.arrow.down")
                    .font(.title2)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Theme.accent.opacity(0.14)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Import into {1}", model.title(for: scope))).font(.title3.weight(.bold))
                    Text(tr("Choose what to copy from other projects or from global, and for which tool."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 10) {
                SegmentedPills(selection: $kind, options: ItemKind.allCases, label: \.shortName)
                .onChange(of: kind) { selected = [] }
                Spacer()
                SearchBox(text: $search)
            }

            HStack(spacing: 10) {
                SectionTitle(text: tr("For tool"))
                ToolChooser(selection: $tool, tools: model.tools(for: scope))
                Spacer()
            }

            ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if sources.isEmpty {
                            Text(tr("No {1} in other projects or in global.", kind.lowercasedPlural))
                                .foregroundStyle(.secondary)
                                .padding(12)
                        }
                        ForEach(sources, id: \.scope) { source in
                            VStack(alignment: .leading, spacing: 4) {
                                SectionTitle(text: model.title(for: source.scope))
                                ForEach(source.items) { item in
                                    HStack(spacing: 8) {
                                        Toggle(isOn: binding(item.id)) {
                                            HStack(spacing: 6) {
                                                Text(item.name).fontWeight(.medium)
                                                    .fixedSize()
                                                ReaderBadges(readers: item.readers, size: 12)
                                                if let summary = item.summary {
                                                    Text(summary)
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(1)
                                                        .truncationMode(.tail)
                                                }
                                            }
                                            .font(.callout)
                                        }
                                        .toggleStyle(.checkbox)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        PreviewButton { preview = .item(item, model: model) }
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }
                .frame(height: 220)
                .card()

            if !plans.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: tr("Preview"))
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                                if index > 0 { Divider() }
                                PlanRow(plan: plan, title: tr("{1} · from {2}", plan.item.name, model.title(for: plan.item.location.scope)))
                            }
                        }
                    }
                    .frame(maxHeight: 200)
                    .card()
                }
                if plans.contains(where: { $0.status == .conflict }) {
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
            }

            HStack {
                Label(tr("A backup is saved before every change"), systemImage: "clock.arrow.circlepath")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(tr("Cancel")) { dismiss() }
                    .buttonStyle(.soft(.secondary))
                    .keyboardShortcut(.cancelAction)
                Button(actionable.count > 1 ? tr("Import ({1})", String(actionable.count)) : tr("Import")) {
                    model.apply(plans, resolution: resolution)
                    dismiss()
                }
                .buttonStyle(.gradient)
                .keyboardShortcut(.defaultAction)
                .disabled(actionable.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 720)
        .previewSheet($preview)
        .background(AppBackground())
        .onAppear {
            let tools = model.tools(for: scope)
            tool = tools.contains(.claudeCode) ? .claudeCode : (tools.first ?? .claudeCode)
        }
    }

    private func binding(_ id: String) -> Binding<Bool> {
        Binding {
            selected.contains(id)
        } set: { isOn in
            if isOn { selected.insert(id) } else { selected.remove(id) }
        }
    }
}
