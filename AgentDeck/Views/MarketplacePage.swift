import AgentDeckKit
import AppKit
import SwiftUI

/// Skills from GitHub sources and MCP servers from the official registry, installable in one step.
/// Uses the network only while it's open (the other network use is Sparkle's update check).
struct MarketplacePage: View {
    @Environment(AppModel.self) private var model

    private enum Tab: Hashable { case skills, servers }
    @State private var tab: Tab = .skills
    @State private var search = ""

    @State private var skills: [MarketplaceSkill] = []
    @State private var loadingSkills = false
    @State private var skillErrors: [String] = []
    @State private var rateLimitedUntil: Date?
    @State private var loadedSkills = false

    @State private var servers: [MarketplaceMCPServer] = []
    @State private var nextCursor: String?
    @State private var loadingServers = false
    @State private var serverError: String?

    @State private var downloading: String?
    @State private var install: NewItemRequest?
    @State private var preview: PreviewContent?

    private var filteredSkills: [MarketplaceSkill] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return skills }
        return skills.filter {
            $0.name.localizedCaseInsensitiveContains(query) || ($0.summary?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    var body: some View {
        Page(description: tab == .skills
             ? tr("Skills from {1}. Add more sources in Settings › General.", model.skillSources.map(\.displayName).joined(separator: ", "))
             : tr("MCP servers from the Claude Marketplace (connectors) and the official MCP registry.")) {
            HStack(spacing: 10) {
                SearchBox(text: $search, prompt: tab == .skills ? tr("Search skills") : tr("Search MCP servers"))
                Spacer()
                SegmentedPills(selection: $tab, options: [.skills, .servers],
                               label: { $0 == .skills ? tr("Skills") : tr("MCP Servers") })
                RoundIconButton(systemImage: "arrow.clockwise", help: tr("Refresh"),
                                spinning: loadingSkills || loadingServers) {
                    Task { tab == .skills ? await loadSkills() : await loadServers(reset: true) }
                }
            }
        } content: {
            if let rateLimitedUntil, rateLimitedUntil > Date() {
                rateLimitBanner(rateLimitedUntil)
            }
            if tab == .skills {
                skillsContent
            } else {
                serversContent
            }
            Label(tr("Third-party items: skills can contain scripts and MCP servers run code on your Mac. Check the content before installing."),
                  systemImage: "exclamationmark.shield")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .pageHeader(tr("Marketplace"))
        .task {
            if !loadedSkills { await loadSkills() }
        }
        .task(id: tab == .servers ? search : nil) {
            guard tab == .servers else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await loadServers(reset: true)
        }
        .sheet(item: $install) { NewItemSheet(request: $0) }
        .previewSheet($preview)
    }

    // MARK: Skills

    @ViewBuilder
    private var skillsContent: some View {
        ForEach(skillErrors, id: \.self) { error in
            CheckRow(title: tr("Couldn't read a source"), detail: error, status: .warning).card()
        }
        if loadingSkills && skills.isEmpty {
            ProgressView(tr("Loading skills…")).frame(maxWidth: .infinity).padding(.vertical, 40)
        } else if filteredSkills.isEmpty && !loadingSkills {
            Text(skills.isEmpty ? tr("No skills found in the sources.") : tr("No results"))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14, alignment: .top)], spacing: 14) {
                ForEach(filteredSkills) { skill in
                    skillCard(skill)
                }
            }
        }
    }

    private func skillCard(_ skill: MarketplaceSkill) -> some View {
        let folderName = skill.path.isEmpty ? skill.source.repo : (skill.path as NSString).lastPathComponent
        let installed = model.isInstalled(kind: .skill, name: folderName)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                KindGlyph(kind: .skill, size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(skill.name).font(.headline).lineLimit(1)
                    Text(skill.summary ?? tr("No description"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3, reservesSpace: true)
                }
            }
            HStack(spacing: 6) {
                Chip(text: skill.source.displayName, systemImage: "shippingbox")
                if installed { Chip(text: tr("Installed"), systemImage: "checkmark", color: Semantic.success) }
                Spacer()
                PreviewButton { previewSkill(skill) }
                if let url = skill.webURL {
                    Button { NSWorkspace.shared.open(url) } label: { Image(systemName: "arrow.up.right.square") }
                        .buttonStyle(.borderless)
                        .help(tr("Open on GitHub"))
                }
                Button {
                    installSkill(skill)
                } label: {
                    if downloading == skill.id {
                        ProgressView().controlSize(.mini)
                    } else {
                        Text(installed ? tr("Install again…") : tr("Install…"))
                    }
                }
                .buttonStyle(.soft)
                .disabled(downloading != nil)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func loadSkills() async {
        loadingSkills = true
        skillErrors = []
        var all: [MarketplaceSkill] = []
        let client = model.github
        for source in model.skillSources {
            do {
                all += try await SkillCatalog.skills(in: source, client: client, cacheDirectory: model.marketplaceCache)
            } catch let limited as GitHubRateLimited {
                rateLimitedUntil = limited.resetDate
            } catch {
                skillErrors.append("\(source.displayName): \(error)")
            }
        }
        if let until = await client.rateLimitedUntil { rateLimitedUntil = until }
        skills = all
        loadingSkills = false
        loadedSkills = true
    }

    private func previewSkill(_ skill: MarketplaceSkill) {
        let client = model.github
        Task {
            do {
                let text = try await SkillCatalog.skillText(skill, client: client)
                preview = PreviewContent(title: skill.name, subtitle: "\(tr("Skill")) · \(skill.source.displayName)", kind: .skill,
                                         text: text, fileURL: nil, isEditable: false, isMarkdown: true)
            } catch {
                model.showToast(tr("Error: {1}", "\(error)"), isError: true)
            }
        }
    }

    private func installSkill(_ skill: MarketplaceSkill) {
        downloading = skill.id
        let client = model.github
        Task {
            do {
                let folder = try await SkillCatalog.download(skill, client: client)
                var draft = NewItemDraft(kind: .skill)
                draft.name = folder.lastPathComponent
                draft.skillFolder = folder
                draft.origin = skill.source.displayName + "/" + skill.path
                install = NewItemRequest(draft: draft, scope: nil, lockKind: true)
            } catch let limited as GitHubRateLimited {
                rateLimitedUntil = limited.resetDate
                model.showToast(GitHubMessages.rateLimited(limited.resetDate), isError: true)
            } catch {
                model.showToast(tr("Error: {1}", "\(error)"), isError: true)
            }
            downloading = nil
        }
    }

    // MARK: MCP servers

    @ViewBuilder
    private var serversContent: some View {
        if let serverError {
            CheckRow(title: tr("Couldn't reach the registry"), detail: serverError, status: .warning).card()
        }
        if loadingServers && servers.isEmpty {
            ProgressView(tr("Searching…")).frame(maxWidth: .infinity).padding(.vertical, 40)
        } else if servers.isEmpty && !loadingServers {
            Text(tr("No results")).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 40)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14, alignment: .top)], spacing: 14) {
                ForEach(servers) { server in
                    serverCard(server)
                }
            }
            if nextCursor != nil {
                Button {
                    Task { await loadServers(reset: false) }
                } label: {
                    if loadingServers { ProgressView().controlSize(.small) } else { Text(tr("Load more")) }
                }
                .buttonStyle(.soft)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func serverCard(_ server: MarketplaceMCPServer) -> some View {
        let installed = model.isInstalled(kind: .mcp, name: server.configName)
        let kinds = server.registry.map {
            Set($0.packages.map(\.registryType)).sorted() + ($0.remotes.isEmpty ? [] : ["remote"])
        } ?? [server.claude?.kind == .hosted ? "remote" : "local"]
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                KindGlyph(kind: .mcp, size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(server.displayName).font(.headline).lineLimit(1)
                    if let subtitle = server.subtitle {
                        Text(subtitle).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                    }
                    Text(server.summary ?? tr("No description"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2, reservesSpace: true)
                }
            }
            HStack(spacing: 6) {
                Chip(text: server.sourceLabel, systemImage: "shippingbox")
                ForEach(kinds, id: \.self) { Chip(text: $0) }
                if let version = server.registry?.version { Chip(text: "v\(version)") }
                if installed { Chip(text: tr("Installed"), systemImage: "checkmark", color: Semantic.success) }
                Spacer()
                if let link = server.websiteURL.flatMap(URL.init(string:)) {
                    Button { NSWorkspace.shared.open(link) } label: { Image(systemName: "arrow.up.right.square") }
                        .buttonStyle(.borderless)
                        .help(tr("Open website"))
                }
                Button {
                    installMCPServer(server, installed: installed)
                } label: {
                    if downloading == server.id {
                        ProgressView().controlSize(.mini)
                    } else {
                        Text(installed ? tr("Install again…") : tr("Install…"))
                    }
                }
                .buttonStyle(.soft)
                .disabled(downloading != nil)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func installMCPServer(_ server: MarketplaceMCPServer, installed: Bool) {
        if let claude = server.claude, claude.kind == .desktopExtension {
            downloading = server.id
            Task {
                do {
                    let result = try await MCPBInstaller.install(claude)
                    install = NewItemRequest(draft: .from(server, config: result.config), scope: nil, lockKind: true)
                    model.showToast(tr("Desktop extension unpacked."))
                } catch {
                    model.showToast(tr("Error: {1}", error.localizedDescription), isError: true)
                }
                downloading = nil
            }
            return
        }
        install = NewItemRequest(draft: .from(server), scope: nil, lockKind: true)
    }

    private func loadServers(reset: Bool) async {
        loadingServers = true
        serverError = nil
        let claudeEntries = ClaudeConnectorsCatalog.matching(search).map(MarketplaceMCPServer.init(claude:))
        do {
            let page = try await MCPRegistry.search(search, cursor: reset ? nil : nextCursor)
            var registry = page.servers.map(MarketplaceMCPServer.init(registry:))
            let claudeIDs = Set(claudeEntries.map(\.configName))
            registry.removeAll { claudeIDs.contains($0.configName) }
            let merged = claudeEntries + registry
            servers = reset ? merged : dedupeServers(servers + merged)
            nextCursor = page.next
        } catch {
            if !(error is CancellationError) {
                serverError = "\(error.localizedDescription)"
                if reset { servers = claudeEntries }
            }
        }
        loadingServers = false
    }

    private func dedupeServers(_ list: [MarketplaceMCPServer]) -> [MarketplaceMCPServer] {
        var seen = Set<String>()
        return list.filter { seen.insert($0.id).inserted }
    }

    // MARK: Rate limit

    private func rateLimitBanner(_ until: Date) -> some View {
        HStack(spacing: 12) {
            StatusCircle(status: .warning)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("GitHub is limiting requests")).font(.callout.weight(.semibold))
                Text(tr("Until {1}. Saved data is still shown. A token raises the limit.",
                        until.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Localization.locale))))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !GitHubAuth.isGHInstalled {
                    Text(tr("Tip: with the GitHub CLI (brew install gh, then gh auth login) AgentDeck uses your login automatically."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            SettingsLink { Text(tr("Add a token…")) }
                .buttonStyle(.soft)
        }
        .padding(16)
        .card(tint: Semantic.warning)
    }
}
