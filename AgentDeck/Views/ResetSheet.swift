import AgentDeckKit
import SwiftUI

/// Brings a tool back to factory settings: removes added skills, rules, MCP servers…,
/// globally and/or in the chosen projects. Everything goes through a restorable backup.
struct ResetSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let tool: ToolID

    // Nothing preselected: scope and kinds must be chosen explicitly.
    @State private var scopes: Set<Scope> = []
    @State private var kinds: Set<ItemKind> = []
    @State private var includeMemory = false
    @State private var confirmation = ""
    @State private var preview: PreviewContent?

    private var isConfirmed: Bool {
        confirmation.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(tool.displayName) == .orderedSame
    }

    private var availableKinds: [ItemKind] {
        ItemKind.allCases.filter { kind in
            model.rules.contains { $0.tool == tool && $0.kind == kind && $0.origin == .native }
        }
    }

    private var plan: ResetPlan {
        let results = model.allScopes.filter(scopes.contains).compactMap { model.results[$0] }
        return Remover.resetPlan(tool: tool, results: results, kinds: kinds)
    }

    private var memoryFolders: [MemoryFolder] {
        guard tool == .claudeCode, includeMemory else { return [] }
        return model.memoryFolders.filter { folder in
            guard let path = folder.projectPath else { return false }
            return scopes.contains(.project(path))
        }
    }

    var body: some View {
        let plan = plan
        let memory = memoryFolders
        let total = plan.removals.count + memory.reduce(0) { $0 + $1.entries.count }

        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(LinearGradient(colors: Semantic.dangerGradient,
                                                             startPoint: .top, endPoint: .bottom)))
                    .shadow(color: Semantic.danger.opacity(0.4), radius: 10, y: 3)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("Factory reset · {1}", tool.displayName)).font(.title2.weight(.bold))
                    Text(tr("Removes what you added to {1}. A full backup is saved first, restorable from Settings › Backups.", tool.displayName))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(tint: Semantic.danger)

            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: tr("Where"))
                    ScrollView {
                        VStack(alignment: .leading, spacing: 7) {
                            Toggle(isOn: binding(.global)) {
                                Label(tr("Global"), systemImage: "globe")
                            }
                            ForEach(model.projects) { project in
                                Toggle(isOn: binding(project.scope)) {
                                    HStack(spacing: 6) {
                                        ProjectIcon(project: project, size: 16)
                                        Text(project.name)
                                    }
                                }
                            }
                        }
                        .toggleStyle(.checkbox)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                    }
                    .frame(height: 170)
                    .card()
                }

                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: tr("What"))
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(availableKinds) { kind in
                            Toggle(isOn: kindBinding(kind)) {
                                Label(kind.displayName, systemImage: Theme.symbol(kind))
                            }
                        }
                        if tool == .claudeCode {
                            Toggle(isOn: $includeMemory) {
                                Label(tr("Project memory"), systemImage: "brain.head.profile")
                            }
                        }
                    }
                    .toggleStyle(.checkbox)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .frame(height: 170, alignment: .top)
                    .card()
                }
                .frame(width: 230)
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: tr("Will be removed · {1}", String(total)))
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if total == 0 {
                            Text(scopes.isEmpty || (kinds.isEmpty && !includeMemory)
                                 ? tr("Choose where and what to reset.")
                                 : tr("Nothing to remove with these choices."))
                                .foregroundStyle(.secondary)
                                .padding(16)
                        }
                        ForEach(Array(plan.removals.enumerated()), id: \.element.id) { index, removal in
                            if index > 0 { Divider().padding(.leading, 18) }
                            HStack(spacing: 10) {
                                KindGlyph(kind: removal.item.kind, size: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(removal.item.name).font(.callout.weight(.semibold))
                                    Text("\(model.title(for: removal.item.location.scope)) · \(removal.item.location.displayPath(home: model.home))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
                                PreviewButton { preview = .item(removal.item, model: model) }
                                if !removal.alsoAffects.isEmpty {
                                    Chip(text: tr("also gone for ") + removal.alsoAffects.map(\.displayName).joined(separator: ", "),
                                         systemImage: "exclamationmark.triangle.fill", color: Semantic.warning)
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                        }
                        ForEach(memory) { folder in
                            Divider().padding(.leading, 18)
                            HStack(spacing: 10) {
                                IconTile(systemImage: "brain.head.profile", color: Color(hex: 0xEC4899), size: 24)
                                Text(tr("Memory of {1}", model.memoryTitle(folder))).font(.callout.weight(.semibold))
                                Spacer()
                                Chip(text: tr("{1} memories", String(folder.entries.count)))
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 220)
                .card()

                if !plan.kept.isEmpty {
                    Label(tr("{1} will keep seeing {2} items of other tools (e.g. {3}) through compatibility reads: they are not touched. You can turn them off in Scan paths.", tool.displayName, String(plan.kept.count), plan.kept.prefix(2).map(\.name).joined(separator: ", ")),
                          systemImage: "info.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(.init(tr("To confirm, type **{1}**", tool.displayName)))
                    .font(.callout)
                HStack(spacing: 10) {
                    TextField(tool.displayName, text: $confirmation)
                        .glassField()
                        .frame(width: 220)
                        .disabled(total == 0)
                    Spacer()
                    Button(tr("Cancel")) { dismiss() }
                        .buttonStyle(.soft(.secondary))
                        .keyboardShortcut(.cancelAction)
                    Button {
                        model.factoryReset(tool, removals: plan.removals.map(\.item), memory: memory)
                        dismiss()
                    } label: {
                        Label(total > 0 ? tr("Remove {1} items", String(total)) : "Ripristina", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(.gradient(Semantic.dangerGradient))
                    .disabled(total == 0 || !isConfirmed)
                }
            }
        }
        .padding(24)
        .frame(width: 720)
        .previewSheet($preview)
        .background(AppBackground())
    }

    private func binding(_ scope: Scope) -> Binding<Bool> {
        Binding {
            scopes.contains(scope)
        } set: { isOn in
            if isOn { scopes.insert(scope) } else { scopes.remove(scope) }
        }
    }

    private func kindBinding(_ kind: ItemKind) -> Binding<Bool> {
        Binding {
            kinds.contains(kind)
        } set: { isOn in
            if isOn { kinds.insert(kind) } else { kinds.remove(kind) }
        }
    }
}
