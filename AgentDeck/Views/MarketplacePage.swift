import AgentDeckKit
import AppKit
import SwiftUI

/// Skills from GitHub sources and MCP servers from the official registry, installable in one step.
/// Uses the network only while it's open (the other network use is Sparkle's update check).
struct MarketplacePage: View {
    @Environment(AppModel.self) private var model

    private enum Tab: Hashable { case skills, servers, plugins }
    @State private var tab: Tab = .skills
    @State private var search = ""
    @State private var pluginsReload = 0

    @State private var skills: [MarketplaceSkill] = []
    @State private var loadingSkills = false
    @State private var skillErrors: [String] = []
    @State private var rateLimitedUntil: Date?
    @State private var loadedSkills = false

    struct RepoChoice {
        let repository: GitHubRepository
        let skills: [MarketplaceSkill]
    }

    @State private var githubResults: [GitHubRepository] = []
    @State private var searchingGitHub = false
    @State private var githubError: String?
    @State private var repoChoice: RepoChoice?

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
        Page(description: pageDescription) {
            HStack(spacing: 10) {
                SearchBox(text: $search, prompt: searchPrompt)
                Spacer()
                SegmentedPills(selection: $tab, options: [.skills, .servers, .plugins], label: tabLabel)
                RoundIconButton(systemImage: "arrow.clockwise", help: tr("Refresh"),
                                spinning: loadingSkills || loadingServers) {
                    switch tab {
                    case .skills: Task { await loadSkills() }
                    case .servers: Task { await loadServers(reset: true) }
                    case .plugins: pluginsReload += 1
                    }
                }
            }
        } content: {
            if let rateLimitedUntil, rateLimitedUntil > Date() {
                rateLimitBanner(rateLimitedUntil)
            }
            switch tab {
            case .skills:
                pluginsHint(tr("Skills inside Claude Code plugins are in the Claude Plugins tab."))
                skillsContent
            case .servers:
                pluginsHint(tr("MCP servers inside Claude Code plugins are in the Claude Plugins tab."))
                serversContent
            case .plugins:
                ClaudePluginsContent(search: search, reload: pluginsReload)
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
        .task(id: tab == .skills ? search : nil) {
            guard tab == .skills else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            await searchGitHub()
        }
        .confirmationDialog(tr("Which skill?"), isPresented: Binding(get: { repoChoice != nil }, set: { if !$0 { repoChoice = nil } }),
                            presenting: repoChoice) { choice in
            ForEach(choice.skills.prefix(15)) { skill in
                Button(skill.name) { installSkill(skill) }
            }
        } message: { choice in
            Text(tr("{1} contains {2} skills.", choice.repository.ref.displayName, String(choice.skills.count)))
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

    private var pageDescription: String {
        switch tab {
        case .skills: tr("Skills from {1}. Add more sources in Settings › General.", model.skillSources.map(\.displayName).joined(separator: ", "))
        case .servers: tr("MCP servers from the Claude Marketplace (connectors) and the official MCP registry.")
        case .plugins: tr("The plugins of Claude Code's /plugin: official marketplace, plugin directory and the marketplaces you added.")
        }
    }

    private var searchPrompt: String {
        switch tab {
        case .skills: tr("Search skills")
        case .servers: tr("Search MCP servers")
        case .plugins: tr("Search plugins")
        }
    }

    private func tabLabel(_ tab: Tab) -> String {
        switch tab {
        case .skills: tr("Skills")
        case .servers: tr("MCP Servers")
        case .plugins: tr("Claude Plugins")
        }
    }

    private func pluginsHint(_ text: String) -> some View {
        Button { tab = .plugins } label: {
            Label(text, systemImage: "puzzlepiece.extension")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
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
            Text(skills.isEmpty ? tr("No skills found in the sources.") : tr("No results in the sources"))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, search.isEmpty ? 40 : 12)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14, alignment: .top)], spacing: 14) {
                ForEach(filteredSkills) { skill in
                    skillCard(skill)
                }
            }
        }
        if search.trimmingCharacters(in: .whitespaces).count >= 2 {
            githubSection
        }
    }

    // MARK: GitHub search

    @ViewBuilder
    private var githubSection: some View {
        HStack(spacing: 8) {
            Label(tr("From GitHub"), systemImage: "magnifyingglass").font(.headline)
            if searchingGitHub { ProgressView().controlSize(.small) }
            Spacer()
            Text(tr("Repositories matching “{1} skill”", search.trimmingCharacters(in: .whitespaces)))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 6)
        if let githubError {
            CheckRow(title: tr("Couldn't search GitHub"), detail: githubError, status: .warning).card()
        } else if githubResults.isEmpty && !searchingGitHub {
            Text(tr("No repositories found")).font(.callout).foregroundStyle(.secondary)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14, alignment: .top)], spacing: 14) {
                ForEach(githubResults) { repository in
                    repositoryCard(repository)
                }
            }
        }
    }

    private func repositoryCard(_ repository: GitHubRepository) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                KindGlyph(kind: .skill, size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(repository.ref.repo).font(.headline).lineLimit(1)
                    Text(repository.ref.owner).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                    Text(repository.summary ?? tr("No description"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3, reservesSpace: true)
                }
            }
            HStack(spacing: 6) {
                Chip(text: "GitHub", systemImage: "shippingbox")
                Chip(text: repository.stars.formatted(), systemImage: "star")
                Spacer()
                if let url = repository.url {
                    Button { NSWorkspace.shared.open(url) } label: { Image(systemName: "arrow.up.right.square") }
                        .buttonStyle(.borderless)
                        .help(tr("Open on GitHub"))
                }
                Button {
                    installFromRepository(repository)
                } label: {
                    if downloading == repository.id {
                        ProgressView().controlSize(.mini)
                    } else {
                        Text(tr("Install…"))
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

    private func searchGitHub() async {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard query.count >= 2 else {
            githubResults = []
            githubError = nil
            return
        }
        searchingGitHub = true
        githubError = nil
        let sources = Set(model.skillSources.map { "\($0.owner)/\($0.repo)".lowercased() })
        do {
            let found = try await model.github.searchRepositories("\(query) skill")
            githubResults = found.filter { !sources.contains("\($0.ref.owner)/\($0.ref.repo)".lowercased()) }
        } catch let limited as GitHubRateLimited {
            githubError = GitHubMessages.rateLimited(limited.resetDate)
        } catch {
            if !(error is CancellationError) { githubError = "\(error)" }
        }
        searchingGitHub = false
    }

    /// Finds the skills of the repository (folders with a SKILL.md), then installs the one chosen.
    private func installFromRepository(_ repository: GitHubRepository) {
        downloading = repository.id
        let client = model.github
        let cache = model.marketplaceCache
        Task {
            do {
                let found = try await SkillCatalog.skills(in: repository.ref, client: client, cacheDirectory: cache)
                downloading = nil
                switch found.count {
                case 0: model.showToast(tr("No SKILL.md in {1}", repository.ref.displayName), isError: true)
                case 1: installSkill(found[0])
                default: repoChoice = RepoChoice(repository: repository, skills: found)
                }
            } catch let limited as GitHubRateLimited {
                downloading = nil
                model.showToast(GitHubMessages.rateLimited(limited.resetDate), isError: true)
            } catch {
                downloading = nil
                model.showToast(tr("Error: {1}", "\(error)"), isError: true)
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

// MARK: - Claude Code plugins

/// The plugins of Claude Code's `/plugin`. Each installs whole in Claude Code (in Terminal),
/// or its skills and MCP servers one by one, for any tool.
private struct ClaudePluginsContent: View {
    @Environment(AppModel.self) private var model
    let search: String
    let reload: Int

    struct Choice: Identifiable {
        let plugin: ClaudePlugin
        let contents: ClaudePluginContents
        let error: String?
        var id: String { plugin.id }
    }

    private static let pageSize = 60

    @State private var plugins: [ClaudePlugin] = []
    @State private var installedIDs: Set<String> = []
    @State private var loading = false
    @State private var officialError: String?
    /// Channel label; empty for every channel.
    @State private var channel = ""
    @State private var limit = pageSize
    @State private var resolving: String?
    @State private var choice: Choice?
    @State private var install: NewItemRequest?
    @State private var addingMarketplace = false
    @State private var marketplaceSource = ""

    private var channels: [String] {
        var seen = Set<String>()
        return plugins.map(\.channel.label).filter { seen.insert($0).inserted }
    }

    private var filtered: [ClaudePlugin] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return plugins.filter { plugin in
            (channel.isEmpty || plugin.channel.label == channel)
                && (query.isEmpty
                    || plugin.displayName.localizedCaseInsensitiveContains(query)
                    || plugin.name.localizedCaseInsensitiveContains(query)
                    || (plugin.summary?.localizedCaseInsensitiveContains(query) ?? false))
        }
    }

    var body: some View {
        let filtered = filtered
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Picker(tr("Channel"), selection: $channel) {
                    Text(tr("All channels")).tag("")
                    ForEach(channels, id: \.self) { Text($0).tag($0) }
                }
                .fixedSize()
                Spacer()
                Text(tr("{1} plugins", String(filtered.count)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(tr("Add Marketplace…")) {
                    marketplaceSource = ""
                    addingMarketplace = true
                }
                .buttonStyle(.soft)
            }
            if let officialError {
                CheckRow(title: tr("Couldn't read the official marketplace"), detail: officialError, status: .warning).card()
            }
            if loading && plugins.isEmpty {
                ProgressView(tr("Loading plugins…")).frame(maxWidth: .infinity).padding(.vertical, 40)
            } else if filtered.isEmpty && !loading {
                Text(tr("No results")).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 40)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14, alignment: .top)], spacing: 14) {
                    ForEach(filtered.prefix(limit)) { plugin in
                        card(plugin)
                    }
                }
                if filtered.count > limit {
                    Button(tr("Load more")) { limit += Self.pageSize }
                        .buttonStyle(.soft)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .task(id: reload) { await load() }
        .onChange(of: search) { limit = Self.pageSize }
        .onChange(of: channel) { limit = Self.pageSize }
        .sheet(item: $choice) { choice in
            PluginInstallSheet(choice: choice) { action in
                self.choice = nil
                perform(action, for: choice.plugin)
            }
        }
        .sheet(item: $install) { NewItemSheet(request: $0) }
        .alert(tr("Add a marketplace to Claude Code"), isPresented: $addingMarketplace) {
            TextField("owner/repo", text: $marketplaceSource)
            Button(tr("Open in Terminal")) { addMarketplace(marketplaceSource) }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("Runs claude plugin marketplace add in Terminal (a GitHub repository, a git URL or a folder). Its plugins then appear here: refresh when it's done."))
        }
    }

    /// `claude plugin marketplace add <source>` in Terminal.
    private func addMarketplace(_ text: String) {
        let source = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty else { return }
        guard let claude = AgentLauncher.executable(for: .claudeCode, home: model.home) else {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("claude plugin marketplace add \(AgentLauncher.shellQuote(source))", forType: .string)
            model.showToast(tr("Claude Code's CLI wasn't found: the command was copied."), isError: true)
            return
        }
        let command = AgentLauncher.shellQuote(claude.path) + " plugin marketplace add " + AgentLauncher.shellQuote(source)
        if model.runInTerminal(command, title: "marketplace") {
            model.showToast(tr("Opened in Terminal. Refresh when it's done."))
        }
    }

    private func card(_ plugin: ClaudePlugin) -> some View {
        let installed = ClaudePluginCatalog.isInstalled(plugin, in: installedIDs)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "puzzlepiece.extension.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color(hex: 0xB8562F)))
                VStack(alignment: .leading, spacing: 3) {
                    Text(plugin.displayName).font(.headline).lineLimit(1)
                    if plugin.displayName != plugin.name {
                        Text(plugin.name).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                    }
                    Text(plugin.summary ?? tr("No description"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3, reservesSpace: true)
                }
            }
            HStack(spacing: 6) {
                Chip(text: plugin.channel.label, systemImage: "shippingbox")
                if plugin.isReviewed { Chip(text: tr("Reviewed"), systemImage: "checkmark.seal") }
                if installed { Chip(text: tr("In Claude Code"), systemImage: "checkmark", color: Semantic.success) }
                Spacer()
                if let url = plugin.webURL {
                    Button { NSWorkspace.shared.open(url) } label: { Image(systemName: "arrow.up.right.square") }
                        .buttonStyle(.borderless)
                        .help(tr("Open website"))
                }
                Button {
                    open(plugin)
                } label: {
                    if resolving == plugin.id {
                        ProgressView().controlSize(.mini)
                    } else {
                        Text(tr("Install…"))
                    }
                }
                .buttonStyle(.soft)
                .disabled(resolving != nil)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func load() async {
        loading = true
        officialError = nil
        let result = await ClaudePluginCatalog.all(home: model.home, client: model.github)
        plugins = result.plugins
        if let error = result.officialError {
            officialError = (error as? GitHubRateLimited).map { GitHubMessages.rateLimited($0.resetDate) } ?? "\(error)"
        }
        installedIDs = ClaudePluginCatalog.installedIDs(home: model.home)
        if !channel.isEmpty && !channels.contains(channel) { channel = "" }
        loading = false
    }

    /// Reads what the plugin contains, then lets the user choose what to install.
    private func open(_ plugin: ClaudePlugin) {
        resolving = plugin.id
        let client = model.github
        Task {
            do {
                let contents = try await ClaudePluginCatalog.contents(of: plugin, client: client)
                choice = Choice(plugin: plugin, contents: contents, error: nil)
            } catch let limited as GitHubRateLimited {
                choice = Choice(plugin: plugin, contents: ClaudePluginContents(), error: GitHubMessages.rateLimited(limited.resetDate))
            } catch {
                choice = Choice(plugin: plugin, contents: ClaudePluginContents(), error: "\(error)")
            }
            resolving = nil
        }
    }

    private func perform(_ action: PluginInstallSheet.Action, for plugin: ClaudePlugin) {
        let origin = tr("Plugin {1} · {2}", plugin.displayName, plugin.channel.label)
        switch action {
        case .wholePlugin:
            installInClaudeCode(plugin)
        case .skill(let skill):
            resolving = plugin.id
            let client = model.github
            Task {
                do {
                    let folder = try await SkillCatalog.download(skill, client: client)
                    present(skillFolder: folder, origin: origin)
                } catch let limited as GitHubRateLimited {
                    model.showToast(GitHubMessages.rateLimited(limited.resetDate), isError: true)
                } catch {
                    model.showToast(tr("Error: {1}", "\(error)"), isError: true)
                }
                resolving = nil
            }
        case .localSkill(let folder):
            present(skillFolder: folder, origin: origin)
        case .server(let server):
            presentLater(NewItemRequest(draft: .from(pluginServer: server.name, config: server.config, origin: origin),
                                        scope: nil, lockKind: true))
        }
    }

    private func present(skillFolder: URL, origin: String) {
        var draft = NewItemDraft(kind: .skill)
        draft.name = skillFolder.lastPathComponent
        draft.skillFolder = skillFolder
        draft.origin = origin
        presentLater(NewItemRequest(draft: draft, scope: nil, lockKind: true))
    }

    /// Opens the "New" sheet once the choice sheet has closed (two sheets can't change in the same update).
    private func presentLater(_ request: NewItemRequest) {
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            install = request
        }
    }

    /// `claude plugin install <name>` in Terminal: Claude Code installs and updates the whole plugin.
    private func installInClaudeCode(_ plugin: ClaudePlugin) {
        guard let claude = AgentLauncher.executable(for: .claudeCode, home: model.home) else {
            let command = "claude plugin install \(AgentLauncher.shellQuote(plugin.installArgument))"
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
            model.showToast(tr("Claude Code's CLI wasn't found: the command was copied."), isError: true)
            return
        }
        let command = AgentLauncher.shellQuote(claude.path) + " plugin install " + AgentLauncher.shellQuote(plugin.installArgument)
        if model.runInTerminal(command, title: plugin.name) {
            model.showToast(tr("Opened in Terminal. Refresh when it's done."))
        }
    }
}

/// What to install from a plugin: the whole plugin in Claude Code, or one of its skills or MCP servers for any tool.
private struct PluginInstallSheet: View {
    enum Action {
        case wholePlugin
        case skill(MarketplaceSkill)
        case localSkill(URL)
        case server(ClaudePluginContents.Server)
    }

    @Environment(\.dismiss) private var dismiss
    let choice: ClaudePluginsContent.Choice
    let onChoose: (Action) -> Void

    private var contents: ClaudePluginContents { choice.contents }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("Install {1}", choice.plugin.displayName)).font(.title3.weight(.semibold))
                Text(choice.plugin.channel.label).font(.caption).foregroundStyle(.secondary)
            }

            SectionCard(tr("Whole plugin")) {
                row(title: tr("In Claude Code"),
                    detail: tr("Runs claude plugin install {1} in Terminal: Claude Code keeps it updated.", choice.plugin.installArgument),
                    symbol: "terminal") { onChoose(.wholePlugin) }
            }

            if let error = choice.error {
                CheckRow(title: tr("Couldn't read the plugin's contents"), detail: error, status: .warning).card()
            } else if choice.plugin.location == nil && choice.plugin.declaredMCPServers == nil {
                Text(tr("This plugin isn't on GitHub: only Claude Code can install it."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                if contents.skillCount > 0 {
                    SectionCard(tr("Skills · for any tool")) {
                        ForEach(contents.skills, id: \.id) { skill in
                            row(title: skill.name, detail: skill.path, symbol: "sparkles") { onChoose(.skill(skill)) }
                        }
                        ForEach(contents.localSkills, id: \.self) { folder in
                            row(title: folder.lastPathComponent, detail: folder.path, symbol: "sparkles") { onChoose(.localSkill(folder)) }
                        }
                    }
                }
                if !contents.servers.isEmpty {
                    SectionCard(tr("MCP servers · for any tool")) {
                        ForEach(contents.servers, id: \.name) { server in
                            row(title: server.name,
                                detail: server.config["url"]?.stringValue ?? server.config["command"]?.stringValue ?? "",
                                symbol: "server.rack") { onChoose(.server(server)) }
                        }
                    }
                }
                if !contents.pluginOnlyServers.isEmpty {
                    Text(tr("Only inside Claude Code (they run the plugin's files): {1}", contents.pluginOnlyServers.joined(separator: ", ")))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if contents.skillCount == 0 && contents.servers.isEmpty {
                    Text(tr("No skills or MCP servers to install separately: install the whole plugin in Claude Code."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                Spacer()
                Button(tr("Cancel")) { dismiss() }
                    .buttonStyle(.soft(.secondary))
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(22)
        .frame(width: 520)
    }

    private func row(title: String, detail: String, symbol: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.medium))
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            Button(tr("Install…"), action: action).buttonStyle(.soft)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }
}
