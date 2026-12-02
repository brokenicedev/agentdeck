import AgentDeckKit
import SwiftUI

/// Installed tools: a card per tool and, below, where each one reads.
struct ToolsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let global = model.results[.global]
        Page(description: tr("{1} of {2} tools detected on this Mac", String(model.installed.count), String(ToolID.allCases.count))) {
            HStack {
                Spacer()
                RoundIconButton(systemImage: "arrow.clockwise", help: tr("Refresh (⌘R)"),
                                spinning: !model.scanning.isEmpty) {
                    model.rescanAll()
                }
            }
        } content: {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14, alignment: .top)], spacing: 14) {
                ForEach(ToolID.allCases) { tool in
                    ToolCard(tool: tool, global: global)
                }
            }

            ForEach(model.detectedTools) { tool in
                let locations = global?.locations.filter { $0.readers.contains(tool) } ?? []
                let projectRules = model.rules.filter { $0.tool == tool && $0.scope == .project }
                SectionCard(tr("{1} · global paths", tool.displayName)) {
                    Text(tr("{1}/{2} present", String(locations.filter(\.exists).count), String(locations.count)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } content: {
                    DividedForEach(locations) { location in
                        LocationRow(location: location, tool: tool)
                    }
                    if !projectRules.isEmpty {
                        Divider()
                        VStack(alignment: .leading, spacing: 8) {
                            Text(tr("In every project it looks in"))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                            FlowChips(items: projectRules.map { rule in
                                (rule.path, Theme.symbol(rule.kind), rule.origin == .native ? Color.secondary : .orange)
                            })
                        }
                        .padding(16)
                    }
                }
            }
        }
        .pageHeader(tr("Tools"))
    }
}

/// Tool card. Fixed structure (same rows for all) so cards have the same height.
private struct ToolCard: View {
    @Environment(AppModel.self) private var model
    let tool: ToolID
    let global: ScanResult?
    @State private var resetting = false

    private static let metrics: [ItemKind] = [.skill, .mcp, .rule, .instruction]

    private func footer(_ presence: ToolPresence, locations: [SourceLocation]) -> String {
        switch presence {
        case .installed: tr("{1} of {2} global paths present", String(locations.filter(\.exists).count), String(locations.count))
        case .configOnly: tr("App or CLI not found: only its files are left. It isn't offered as a destination.")
        case .absent: tr("Not installed on this Mac")
        }
    }

    var body: some View {
        let presence = model.presence(of: tool)
        let installed = presence == .installed
        // Same visible items as in the rest of the app (without built-in skills, if hidden).
        let items = model.items(in: .global).filter { $0.readers.contains(tool) }
        let locations = global?.locations.filter { $0.readers.contains(tool) } ?? []

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ToolGlyph(tool: tool, size: 36)
                    .saturation(installed ? 1 : 0)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tool.displayName).font(.headline)
                    HStack(spacing: 5) {
                        StatusDot(active: presence != .absent, color: installed ? .green : .orange)
                        Text(installed ? tr("Installed") : presence == .configOnly ? tr("Files only") : tr("Not found"))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                if presence != .absent {
                    Menu {
                        Button(tr("Show Paths")) { model.push(.paths(.global)) }
                        Divider()
                        Button(tr("Factory Reset…"), role: .destructive) { resetting = true }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help(tr("More actions"))
                }
            }

            HStack(spacing: 0) {
                ForEach(Self.metrics) { kind in
                    let count = items.filter { $0.kind == kind }.count
                    VStack(alignment: .leading, spacing: 3) {
                        Text(presence != .absent ? "\(count)" : "–")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(count > 0 ? .primary : .tertiary)
                        Label(kind.shortName, systemImage: Theme.symbol(kind))
                            .font(.caption)
                            .foregroundStyle(count > 0 ? Theme.color(kind) : .secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Divider()

            Text(footer(presence, locations: locations))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
        .opacity(presence == .absent ? 0.6 : 1)
        .sheet(isPresented: $resetting) {
            ResetSheet(tool: tool)
        }
    }
}

/// Chips that wrap.
struct FlowChips: View {
    let items: [(String, String, Color)]

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Chip(text: item.0, systemImage: item.1, color: item.2)
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Where each tool reads in a specific scope.
struct PathsPage: View {
    @Environment(AppModel.self) private var model
    let scope: Scope

    var body: some View {
        let result = model.results[scope]
        let locations = result?.locations ?? []
        Page(description: tr("Paths checked in {1}: a green dot means they exist", model.title(for: scope))) {
            ForEach(result?.issues ?? []) { issue in
                CheckRow(title: issue.url.lastPathComponent, detail: issue.message, status: .error)
                    .card()
            }
            ForEach(model.tools(for: scope)) { tool in
                let own = locations.filter { $0.readers.contains(tool) }
                if !own.isEmpty {
                    SectionCard(tool.displayName) {
                        Text(tr("{1}/{2} present", String(own.filter(\.exists).count), String(own.count)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } content: {
                        DividedForEach(own) { location in
                            LocationRow(location: location, tool: tool)
                        }
                    }
                }
            }
            Button {
                model.navigate(.reads)
            } label: {
                Text(tr("Manage scan paths (compatibility and custom rules)"))
            }
            .buttonStyle(.soft)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .pageHeader(tr("Paths · {1}", model.title(for: scope)))
    }
}
