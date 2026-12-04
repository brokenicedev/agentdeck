import AgentDeckKit
import AppKit
import DeckDesign
import SwiftUI

/// Window: the theme background covers everything; on top, the glass sidebar and the content.
/// No system containers for the layout, so sidebar, title and pages are continuous.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var sidebarVisible = true

    var body: some View {
        ThemeReader { palette in
            let _ = Theme.update(from: palette)
            layout
                .tint(palette.accent)
                .id(model.language)
        }
        .onAppear { applyAppearance() }
        .onChange(of: model.preferredScheme) { applyAppearance() }
        .transaction { transaction in
            if model.reduceMotion { transaction.animation = nil }
        }
    }

    private var detailColumn: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 52)
            currentPage
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlayPreferenceValue(PageHeaderKey.self, alignment: .top) { (header: PageHeaderInfo?) in
            PageHeaderBar(
                title: header?.title ?? "",
                actions: header?.actions,
                leadingInset: sidebarVisible ? 0 : 84,
                onToggleSidebar: sidebarVisible ? nil : { toggleSidebar() }
            )
        }
    }

    private var columns: some View {
        HStack(spacing: 0) {
            if sidebarVisible {
                SidebarView(onToggle: toggleSidebar)
                    .transition(.move(edge: .leading))
            }
            detailColumn
        }
    }

    private var layout: some View {
        columns
        .background(AppBackground())
        .ignoresSafeArea(.container, edges: .top)
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(toast.isError ? 6 : 3.5))
                        withAnimation { model.toast = nil }
                    }
            }
        }
        .task { model.rescanAll() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.rescanIfStale()
        }
    }

    private func toggleSidebar() {
        withAnimation(.easeOut(duration: 0.2)) { sidebarVisible.toggle() }
    }

    private func applyAppearance() {
        switch model.preferredScheme {
        case .dark?: NSApp.appearance = NSAppearance(named: .darkAqua)
        case .light?: NSApp.appearance = NSAppearance(named: .aqua)
        default: NSApp.appearance = nil
        }
    }

    @ViewBuilder
    private var currentPage: some View {
        if let route = model.path.last {
            destination(route)
        } else {
            switch model.selection ?? .overview {
            case .overview: OverviewPage()
            case .projects: ProjectsPage()
            case .global: ScopePage(scope: .global)
            case .library(let kind): LibraryPage(kind: kind).id(kind)
            case .memory: MemoryPage()
            case .marketplace: if model.marketplaceEnabled { MarketplacePage() } else { OverviewPage() }
            case .skillsCLI: SkillsCLIPage()
            case .tools: ToolsPage()
            case .reads: ReadsPage()
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .project(let id):
            if let project = model.project(id) {
                ScopePage(scope: project.scope).id(project.id)
            } else {
                ContentUnavailableView(tr("Project removed"), systemImage: "folder.badge.minus")
            }
        case .item(let id):
            ItemDetailPage(itemID: id).id(id)
        case .paths(let scope):
            PathsPage(scope: scope)
        case .memory(let id):
            MemoryDetailPage(folderID: id).id(id)
        }
    }
}

/// Top bar: back, page title, actions. Transparent over the theme background.
private struct PageHeaderBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let title: String
    let actions: AnyView?
    let leadingInset: CGFloat
    let onToggleSidebar: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            if let onToggleSidebar {
                HeaderIconButton(systemImage: "sidebar.left", help: tr("Show sidebar"), action: onToggleSidebar)
            }
            if !model.path.isEmpty {
                HeaderIconButton(systemImage: "chevron.left", help: tr("Back (⌘[)")) {
                    model.path.removeLast()
                }
                .keyboardShortcut("[", modifiers: .command)
            }
            Text(title)
                .font(.system(size: 19, weight: .bold))
                .lineLimit(1)
            Spacer()
            if let actions {
                HStack(spacing: 8) { actions }
            }
            DeckHelpToolbarButton {
                model.guideTopic = model.currentGuideTopic
                openWindow(id: DeckGuide.windowID)
            }
        }
        .padding(.leading, 32 + leadingInset)
        .padding(.trailing, 24)
        .frame(height: 52)
    }
}

/// Small round glass button for the top bar.
struct HeaderIconButton: View {
    let systemImage: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .card(cornerRadius: 14)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - Sidebar

/// Glass sidebar over the theme background, with selection in the theme color.
struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let onToggle: () -> Void

    var body: some View {
        let palette = model.palette(for: scheme)
        VStack(alignment: .leading, spacing: 0) {
            // Room for the window's traffic lights, with the button that hides the sidebar.
            HStack {
                Spacer()
                HeaderIconButton(systemImage: "sidebar.left", help: tr("Hide sidebar"), action: onToggle)
            }
            .padding(.horizontal, 12)
            .frame(height: 52)

            HStack(spacing: 8) {
                Image("AppToolbarMark")
                    .resizable()
                    .renderingMode(.template)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 22, height: 22)
                    .foregroundStyle(.primary)
                Text("AgentDeck")
                    .font(.system(size: 15, weight: .bold))
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 2) {
                    row(.overview, tr("Overview"), "sparkles.rectangle.stack", Color(hex: 0x3B82F6))
                    row(.projects, tr("Projects"), "folder.fill", Color(hex: 0xF59E0B), count: model.projects.count)
                    row(.global, tr("Global"), "globe", Color(hex: 0x14B8A6), count: model.items(in: .global).count)
                    ForEach(ItemKind.allCases) { kind in
                        row(.library(kind), kind.displayName, sidebarSymbol(kind), Theme.color(kind),
                            count: model.library(kind).count)
                    }
                    row(.memory, tr("Memory"), "brain.head.profile", Color(hex: 0xEC4899),
                        count: model.memoryFolders.reduce(0) { $0 + $1.entries.count })
                    if model.marketplaceEnabled {
                        row(.marketplace, tr("Marketplace"), "shippingbox.fill", Color(hex: 0xF97316))
                    }
                    if model.showsSkillsCLI {
                        row(.skillsCLI, tr("Skills CLI"), "shippingbox.circle.fill", SkillsCLIPage.color,
                            count: model.agentsSkillCount)
                    }
                    row(.tools, tr("Tools"), "wrench.and.screwdriver.fill", Color(hex: 0x64748B), count: model.installed.count)
                    row(.reads, tr("Scan paths"), "folder.badge.gearshape", Color(hex: 0x06B6D4))
                }
                .padding(.horizontal, 10)
            }

            SidebarFooter()
                .padding(10)
        }
        .frame(width: 232)
        .background(model.reduceTransparency ? palette.cardSolid : palette.sidebarFill)
        .overlay(alignment: .trailing) {
            Rectangle().fill(palette.cardStroke).frame(width: 1)
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.addProjects(urls)
            return true
        }
    }

    private func sidebarSymbol(_ kind: ItemKind) -> String {
        switch kind {
        case .skill: "sparkles"
        case .mcp: "server.rack"
        case .rule: "list.bullet.rectangle.fill"
        case .instruction: "doc.text.fill"
        case .agent: "person.crop.square.fill"
        case .command: "terminal.fill"
        }
    }

    private func row(_ item: SidebarItem, _ title: String, _ symbol: String, _ color: Color, count: Int = 0) -> some View {
        SidebarRow(item: item, title: title, symbol: symbol, color: color, count: count)
    }
}

private struct SidebarRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let item: SidebarItem
    let title: String
    let symbol: String
    let color: Color
    let count: Int
    @State private var hovering = false

    var body: some View {
        let selected = model.selection == item
        let palette = model.palette(for: scheme)
        Button {
            model.navigate(item)
        } label: {
            HStack(spacing: 9) {
                IconTile(systemImage: symbol, color: color, size: 22)
                Text(title)
                    .font(.system(size: 13, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.white : Color.primary)
                Spacer()
                if count > 0 {
                    Text("\(count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(selected ? Color.white.opacity(0.85) : Color.secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? palette.accent : (hovering ? Color.primary.opacity(0.06) : .clear))
            )
            .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Bottom of the sidebar: main action and last scan status.
private struct SidebarFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            Button {
                model.presentAddProject()
            } label: {
                Label(tr("Add Project"), systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.soft)
            Button {
                model.rescanAll()
            } label: {
                Group {
                    if model.scanning.isEmpty {
                        Image(systemName: "arrow.clockwise")
                    } else {
                        ProgressView().controlSize(.mini)
                    }
                }
                .frame(width: 16, height: 16)
            }
            .buttonStyle(.soft(.secondary))
            .help(lastScanText)
        }
    }

    private var lastScanText: String {
        guard let date = model.lastFullScan else { return tr("Refresh") }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Localization.locale
        return tr("Refreshed {1} · click to refresh (⌘R)", formatter.localizedString(for: date, relativeTo: Date()))
    }
}
