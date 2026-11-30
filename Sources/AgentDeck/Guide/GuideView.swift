import AgentDeckKit
import SwiftUI

/// "AgentDeck Help" window: topics on the left, content on the right.
struct GuideView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var search = ""

    private var topics: [GuideTopic] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return GuideTopic.allCases }
        return GuideTopic.allCases.filter { $0.section.searchableText.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        let palette = model.palette(for: scheme)
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Help"))
                    .font(.system(size: 15, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.top, 40)
                SearchBox(text: $search, prompt: tr("Search help"))
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(topics) { topic in
                            GuideTopicRow(topic: topic, selected: model.guideTopic == topic) {
                                model.guideTopic = topic
                            }
                        }
                        if topics.isEmpty {
                            Text(tr("No results"))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(.top, 20)
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(width: 240)
            .background(model.reduceTransparency ? palette.cardSolid : palette.sidebarFill)
            .overlay(alignment: .trailing) { Rectangle().fill(palette.cardStroke).frame(width: 1) }

            GuideArticle(section: model.guideTopic.section, topic: model.guideTopic)
                .id(model.guideTopic)
        }
        .background(AppBackground())
        .ignoresSafeArea(.container, edges: .top)
        .frame(minWidth: 820, minHeight: 560)
        .id(model.language)
        .tint(palette.accent)
    }
}

private struct GuideTopicRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let topic: GuideTopic
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let section = topic.section
        Button(action: action) {
            HStack(spacing: 9) {
                IconTile(systemImage: section.symbol, color: section.color, size: 22)
                Text(section.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.white : Color.primary)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? model.palette(for: scheme).accent : (hovering ? Color.primary.opacity(0.06) : .clear))
            )
            .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct GuideArticle: View {
    @Environment(AppModel.self) private var model
    let section: GuideSection
    let topic: GuideTopic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 16) {
                    IconTile(systemImage: section.symbol, color: section.color, size: 48)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(section.title).font(.title.weight(.bold))
                        Text(.init(section.intro))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.bottom, 4)

                ForEach(Array(section.blocks.enumerated()), id: \.offset) { _, block in
                    blockView(block)
                }

                navigation
            }
            .padding(.horizontal, 36)
            .padding(.top, 44)
            .padding(.bottom, 36)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private func blockView(_ block: GuideBlock) -> some View {
        switch block {
        case .heading(let text):
            SectionTitle(text: text)
                .padding(.top, 6)
        case .paragraph(let text):
            Text(.init(text))
                .font(.callout)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        case .steps(let steps):
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    if index > 0 { Divider().padding(.leading, 52) }
                    HStack(alignment: .top, spacing: 14) {
                        Text("\(index + 1)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(Theme.accent))
                        Text(.init(step))
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                }
            }
            .padding(.vertical, 4)
            .card()
        case .bullets(let items):
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    if index > 0 { Divider().padding(.leading, 40) }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Circle().fill(section.color).frame(width: 6, height: 6)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                        Text(.init(item))
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                }
            }
            .padding(.vertical, 4)
            .card()
        case .code(let code):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
        case .tip(let text):
            callout(text, symbol: "lightbulb.fill", tint: Semantic.success)
        case .warning(let text):
            callout(text, symbol: "exclamationmark.triangle.fill", tint: Semantic.warning)
        case .table(let rows):
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Divider().padding(.leading, 16) }
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        Text(.init(row.0))
                            .font(.callout.weight(.semibold))
                            .frame(width: 170, alignment: .leading)
                        Text(.init(row.1))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                }
            }
            .padding(.vertical, 4)
            .card()
        }
    }

    private func callout(_ text: String, symbol: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .font(.callout)
            Text(.init(text))
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .card(tint: tint)
    }

    /// Argomento precedente e successivo.
    private var navigation: some View {
        let all = GuideTopic.allCases
        let index = all.firstIndex(of: topic) ?? 0
        return HStack {
            if index > 0 {
                Button {
                    model.guideTopic = all[index - 1]
                } label: {
                    Label(all[index - 1].section.title, systemImage: "chevron.left")
                }
                .buttonStyle(.soft)
            }
            Spacer()
            if index < all.count - 1 {
                Button {
                    model.guideTopic = all[index + 1]
                } label: {
                    HStack(spacing: 6) {
                        Text(all[index + 1].section.title)
                        Image(systemName: "chevron.right")
                    }
                }
                .buttonStyle(.soft)
            }
        }
        .padding(.top, 10)
    }
}

extension AppModel {
    /// Help topic matching the open page.
    var currentGuideTopic: GuideTopic {
        if let route = path.last {
            switch route {
            case .project: return .projectPage
            case .item: return .item
            case .paths: return .reads
            case .memory: return .memory
            }
        }
        switch selection ?? .overview {
        case .overview: return .overview
        case .projects: return .projects
        case .global: return .global
        case .library(let kind): return kind == .agent ? .agentsExample : .library
        case .memory: return .memory
        case .marketplace: return .marketplace
        case .skillsCLI: return .skillsCLI
        case .tools: return .tools
        case .reads: return .reads
        }
    }
}
