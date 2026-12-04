import AgentDeckKit
import AppKit
import SwiftUI

/// Sidebar entries.
enum SidebarItem: Hashable {
    case overview
    case projects
    case global
    case library(ItemKind)
    case memory
    case marketplace
    case skillsCLI
    case tools
    case reads
}

/// Pages reachable inside a section.
enum Route: Hashable {
    case project(UUID)
    case item(String)
    case paths(Scope)
    case memory(String)
}

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var isError = false
}

/// Copy request: the item plus a suggested destination.
struct CopyRequest: Identifiable {
    let id = UUID()
    var item: ConfigItem
    var preset: CopyTarget?
}

/// An item name with every location it appears in (library view).
struct LibraryEntry: Identifiable {
    var name: String
    var kind: ItemKind
    var items: [ConfigItem]
    var id: String { "\(kind.rawValue)/\(name)" }
    var summary: String? { items.lazy.compactMap(\.summary).first }
    var readers: [ToolID] { Array(Set(items.flatMap(\.readers))).sorted() }
}

@MainActor
@Observable
final class AppModel {
    let home = FileManager.default.homeDirectoryForCurrentUser
    let store: StateStore
    let backups: BackupService

    private(set) var state: AppState
    private(set) var installed: [ToolID] = []
    /// Tools whose app or CLI is gone but whose files are still there: still read, never a target.
    private(set) var configOnly: [ToolID] = []
    private(set) var results: [Scope: ScanResult] = [:]
    private(set) var scanning: Set<Scope> = []
    private(set) var suggestions: [String] = []
    private(set) var lastFullScan: Date?

    var selection: SidebarItem? = .overview {
        didSet {
            if oldValue != selection { path = [] }
        }
    }
    var path: [Route] = []
    var toast: ToastMessage?

    /// Skills built into the tools (e.g. ~/.cursor/skills-cursor) are hidden by default:
    /// there are many and they can't be managed.
    var showBuiltIns = UserDefaults.standard.bool(forKey: "showBuiltIns") {
        didSet { UserDefaults.standard.set(showBuiltIns, forKey: "showBuiltIns") }
    }

    // MARK: Appearance
    var themePreset = ThemePreset(rawValue: UserDefaults.standard.string(forKey: "theme.preset") ?? "") ?? .snowflake {
        didSet { UserDefaults.standard.set(themePreset.rawValue, forKey: "theme.preset") }
    }
    var appearance = AppearanceScheme(rawValue: UserDefaults.standard.string(forKey: "theme.appearance") ?? "") ?? .system {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "theme.appearance") }
    }
    var density = Density(rawValue: UserDefaults.standard.string(forKey: "theme.density") ?? "") ?? .comfortable {
        didSet { UserDefaults.standard.set(density.rawValue, forKey: "theme.density") }
    }
    var reduceTransparency = UserDefaults.standard.bool(forKey: "theme.reduceTransparency") {
        didSet { UserDefaults.standard.set(reduceTransparency, forKey: "theme.reduceTransparency") }
    }
    var reduceMotion = UserDefaults.standard.bool(forKey: "theme.reduceMotion") {
        didSet { UserDefaults.standard.set(reduceMotion, forKey: "theme.reduceMotion") }
    }

    /// Interface language (English by default). Changing it rebuilds every view.
    var language = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .english {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: "language")
            Localization.language = language
        }
    }

    /// Menu bar icon (on by default).
    var showMenuBar = UserDefaults.standard.object(forKey: "menuBar.visible") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showMenuBar, forKey: "menuBar.visible") }
    }

    /// Marketplace of skills and MCP servers (the only feature that uses the network).
    var marketplaceEnabled = UserDefaults.standard.object(forKey: "marketplace.enabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(marketplaceEnabled, forKey: "marketplace.enabled") }
    }

    /// Use the token of an authenticated `gh` CLI when there's no saved token.
    var useGHToken = UserDefaults.standard.object(forKey: "github.useGH") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(useGHToken, forKey: "github.useGH")
            resetGitHubClient()
        }
    }

    /// Bundle identifier of the editor used to open files ("" = system default).
    var preferredEditor = UserDefaults.standard.string(forKey: "editor") ?? "" {
        didSet { UserDefaults.standard.set(preferredEditor, forKey: "editor") }
    }

    /// Topic shown in the guide window.
    var guideTopic: GuideTopic = .start

    // MARK: Memory and backups
    private(set) var memoryFolders: [MemoryFolder] = []
    private(set) var backupRecords: [BackupRecord] = []

    // MARK: Skills CLI (.agents)
    private(set) var skillsCLI: SkillsCLI.Installation?
    private(set) var agentsInventories: [Scope: [SkillsCLI.Entry]] = [:]

    init() {
        Localization.register(italianStrings, for: .italian)
        let support = StateStore.applicationSupportDirectory()
        store = StateStore(url: support.appending(path: "state.json"))
        backups = BackupService(root: support.appending(path: "Backups"))
        state = store.load()
        Localization.language = language
        refreshInstalledTools()
    }

    // MARK: - Derived data

    var rules: [ReadRule] { Catalog.effectiveRules(state: state) }
    var projects: [Project] { state.projects }

    func project(_ id: UUID) -> Project? {
        state.projects.first { $0.id == id }
    }

    func project(for scope: Scope) -> Project? {
        guard let path = scope.projectPath else { return nil }
        return state.projects.first { $0.path == path }
    }

    func title(for scope: Scope) -> String {
        project(for: scope)?.name ?? tr("Global")
    }

    var allScopes: [Scope] {
        [.global] + state.projects.map(\.scope)
    }

    /// Visible items of a scope (without built-in ones, if hidden).
    func items(in scope: Scope) -> [ConfigItem] {
        (results[scope]?.items ?? []).filter { showBuiltIns || !$0.location.isBuiltIn }
    }

    /// All visible items: global and from every project.
    var allItems: [ConfigItem] {
        allScopes.flatMap(items(in:))
    }

    func item(id: String) -> ConfigItem? {
        allScopes.lazy.compactMap { self.results[$0]?.items.first { $0.id == id } }.first
    }

    var builtInCount: Int {
        results[.global]?.items.filter(\.location.isBuiltIn).count ?? 0
    }

    /// The same item (kind and name) in other locations.
    func occurrences(of item: ConfigItem) -> [ConfigItem] {
        allItems.filter { $0.kind == item.kind && $0.name == item.name && $0.id != item.id }
    }

    func library(_ kind: ItemKind) -> [LibraryEntry] {
        let groups = Dictionary(grouping: allItems.filter { $0.kind == kind }, by: \.name)
        return groups.map { LibraryEntry(name: $0.key, kind: kind, items: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Tools that make sense in a scope (Claude Desktop has no project configuration).
    func tools(for scope: Scope) -> [ToolID] {
        if scope.isGlobal { return installed }
        return installed.filter { tool in rules.contains { $0.tool == tool && $0.scope == .project } }
    }

    /// Global items visible in a project by at least one of its tools.
    func inheritedItems(for scope: Scope) -> [ConfigItem] {
        guard !scope.isGlobal else { return [] }
        let tools = tools(for: scope)
        return items(in: .global).filter { $0.readers.contains(where: tools.contains) }
    }

    func isSameContent(_ a: ConfigItem, _ b: ConfigItem) -> Bool {
        switch (a.content, b.content) {
        case (.mcp(let x), .mcp(let y)): x.config.isEquivalent(to: y.config)
        case (.text(let x), .text(let y)): x == y
        default: false
        }
    }

    func abbreviate(_ path: String) -> String {
        path.hasPrefix(home.path) ? "~" + path.dropFirst(home.path.count) : path
    }

    // MARK: - Navigation

    func navigate(_ item: SidebarItem, then route: Route? = nil) {
        selection = item
        path = route.map { [$0] } ?? []
    }

    func push(_ route: Route) {
        path.append(route)
    }

    // MARK: - Scanning

    func refreshInstalledTools() {
        let presence = ToolID.allCases.map { ($0, $0.presence(home: home)) }
        installed = presence.filter { $0.1 == .installed }.map(\.0)
        configOnly = presence.filter { $0.1 == .configOnly }.map(\.0)
    }

    func presence(of tool: ToolID) -> ToolPresence {
        installed.contains(tool) ? .installed : configOnly.contains(tool) ? .configOnly : .absent
    }

    /// Tools with something to read: installed, or with files left behind.
    var detectedTools: [ToolID] {
        ToolID.allCases.filter { installed.contains($0) || configOnly.contains($0) }
    }

    func rescanAll() {
        lastFullScan = Date()
        refreshInstalledTools()
        // Links first, so the scan already sees them.
        syncAgentsLinks()
        rescan(.global)
        for project in state.projects {
            rescan(project.scope)
        }
        suggestions = KnownProjects.suggestions(home: home, excluding: Set(state.projects.map(\.path)))
        refreshMemory()
        refreshBackups()
    }

    /// Rescans when the app comes back to the foreground, but not more often than every few seconds.
    func rescanIfStale() {
        guard let lastFullScan, Date().timeIntervalSince(lastFullScan) > 3 else { return }
        rescanAll()
    }

    func rescan(_ scope: Scope) {
        scanning.insert(scope)
        let rules = rules
        let detected = Set(detectedTools)
        let home = home
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Scanner.scan(scope: scope, rules: rules, installed: detected, home: home)
            }.value
            results[scope] = result
            scanning.remove(scope)
        }
    }

    // MARK: - Projects

    func presentAddProject() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = tr("Add")
        panel.message = tr("Choose one or more project folders")
        if panel.runModal() == .OK {
            addProjects(panel.urls)
        }
    }

    func addProjects(_ urls: [URL], open: Bool = true) {
        var added: Project?
        for url in urls {
            var isDirectory: ObjCBool = false
            let path = url.standardizedFileURL.path
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue,
                  !state.projects.contains(where: { $0.path == path }) else { continue }
            let project = Project(name: url.lastPathComponent, path: path)
            state.projects.append(project)
            added = project
            rescan(project.scope)
        }
        guard let added else { return }
        save()
        suggestions.removeAll { path in state.projects.contains { $0.path == path } }
        if open {
            navigate(.projects, then: .project(added.id))
        }
    }

    func removeProject(_ project: Project) {
        state.projects.removeAll { $0.id == project.id }
        results[project.scope] = nil
        path.removeAll { $0 == .project(project.id) }
        save()
        suggestions = KnownProjects.suggestions(home: home, excluding: Set(state.projects.map(\.path)))
    }

    func renameProject(_ project: Project, to name: String) {
        guard let index = state.projects.firstIndex(where: { $0.id == project.id }), !name.isEmpty else { return }
        state.projects[index].name = name
        save()
    }

    // MARK: - Reads

    func isRuleEnabled(_ rule: ReadRule) -> Bool {
        state.ruleOverrides[rule.id] ?? rule.enabledByDefault
    }

    func setRule(_ rule: ReadRule, enabled: Bool) {
        state.ruleOverrides[rule.id] = enabled == rule.enabledByDefault ? nil : enabled
        save()
        rescanAll()
    }

    func addCustomRule(_ rule: ReadRule) -> Bool {
        guard !Catalog.allRules(state: state).contains(where: { $0.rule.id == rule.id }) else {
            showToast(tr("This read already exists"), isError: true)
            return false
        }
        state.customRules.append(rule)
        save()
        rescanAll()
        return true
    }

    func removeCustomRule(_ rule: ReadRule) {
        state.customRules.removeAll { $0.id == rule.id }
        state.ruleOverrides[rule.id] = nil
        save()
        rescanAll()
    }

    // MARK: - Copy

    func plan(_ item: ConfigItem, to target: CopyTarget) -> CopyPlan {
        CopyPlanner.plan(item: item, target: target, rules: rules, home: home)
    }

    func apply(_ plans: [CopyPlan], resolution: ConflictResolution) {
        var written = 0
        var failures: [String] = []
        var touched = Set<Scope>()
        for plan in plans {
            do {
                if case .written = try CopyPlanner.apply(plan, resolution: resolution, backups: backups) {
                    written += 1
                    touched.insert(plan.target.scope)
                }
            } catch {
                failures.append("\(plan.item.name): \(error)")
            }
        }
        touched.forEach(rescan)
        refreshBackups()
        if let failure = failures.first {
            showToast(tr("Error: {1}", failure), isError: true)
        } else if written == 0 {
            showToast(tr("Nothing to copy"))
        } else {
            showToast(trCount(written, one: "Copied. Backup saved.", other: "Copied {1} items. Backups saved."))
        }
    }

    // MARK: - Deletion and factory reset

    /// Deletes items (files, folders or MCP entries) with a single backup session.
    func remove(_ items: [ConfigItem], label: String) {
        guard !items.isEmpty else { return }
        var session = backups.startSession(label: label)
        do {
            let count = try Remover.remove(items, session: &session)
            showToast(trCount(count, one: "Deleted. You can restore it from Settings › Backups.",
                              other: "Deleted {1} items. Backup in Settings › Backups."))
        } catch {
            showToast(tr("Error: {1}", "\(error)"), isError: true)
        }
        rescanAll()
    }

    /// Brings a tool back to factory settings in the chosen scopes.
    func factoryReset(_ tool: ToolID, removals: [ConfigItem], memory: [MemoryFolder]) {
        var session = backups.startSession(label: tr("Factory reset · {1}", tool.displayName))
        do {
            var count = try Remover.remove(removals, session: &session)
            for folder in memory {
                try ClaudeMemory.clear(folder, session: &session)
                count += folder.entries.count
            }
            showToast(tr("{1} reset: {2} items removed. Backup in Settings › Backups.", tool.displayName, String(count)))
        } catch {
            showToast(tr("Error during the reset: {1}. Files already touched are in the backup.", "\(error)"), isError: true)
        }
        rescanAll()
    }

    // MARK: - Memory (Claude Code)

    func refreshMemory() {
        memoryFolders = ClaudeMemory.folders(home: home, projectPaths: state.projects.map(\.path))
    }

    func memoryFolder(for scope: Scope) -> MemoryFolder? {
        guard let path = scope.projectPath else { return nil }
        return memoryFolders.first { $0.projectPath == path }
    }

    func memoryFolder(id: String) -> MemoryFolder? {
        memoryFolders.first { $0.id == id }
    }

    func memoryTitle(_ folder: MemoryFolder) -> String {
        if let path = folder.projectPath {
            return state.projects.first { $0.path == path }?.name ?? URL(fileURLWithPath: path).lastPathComponent
        }
        // No matching project: the last part of the slug is usually the folder name.
        return folder.slug.split(separator: "-").last.map(String.init) ?? folder.slug
    }

    func saveMemory(_ text: String, to url: URL) {
        var session = backups.startSession(label: tr("Memory edit"))
        do {
            try ClaudeMemory.save(text, to: url, session: &session)
            showToast(tr("Memory saved"))
        } catch {
            showToast(tr("Error: {1}", error.localizedDescription), isError: true)
        }
        refreshMemory()
        refreshBackups()
    }

    func deleteMemory(_ entry: MemoryEntry) {
        var session = backups.startSession(label: tr("Memory deleted · {1}", entry.name))
        do {
            try ClaudeMemory.delete(entry, session: &session)
            showToast(tr("Memory deleted"))
        } catch {
            showToast(tr("Error: {1}", error.localizedDescription), isError: true)
        }
        refreshMemory()
        refreshBackups()
    }

    func clearMemory(_ folder: MemoryFolder) {
        var session = backups.startSession(label: tr("Memory cleared · {1}", memoryTitle(folder)))
        do {
            try ClaudeMemory.clear(folder, session: &session)
            showToast(tr("{1} memory cleared", memoryTitle(folder)))
        } catch {
            showToast(tr("Error: {1}", error.localizedDescription), isError: true)
        }
        refreshMemory()
        refreshBackups()
    }

    // MARK: - Backups

    func refreshBackups() {
        backupRecords = backups.records()
    }

    func restore(_ record: BackupRecord) {
        do {
            try backups.restore(record)
            showToast(tr("Restored “{1}”. The previous state was saved.", record.label))
        } catch {
            showToast(tr("Restore error: {1}", error.localizedDescription), isError: true)
        }
        rescanAll()
    }

    func deleteBackup(_ record: BackupRecord) {
        try? backups.delete(record)
        refreshBackups()
    }

    // MARK: - Editors and files

    /// Installed tools an item of `kind` can be written for. Claude Desktop has no skills folder
    /// (skills are uploaded from its settings), so it's left out for skills.
    func targetTools(for kind: ItemKind) -> [ToolID] {
        kind == .skill ? installed.filter { $0 != .claudeDesktop } : installed
    }

    /// Editors offered in Settings, when installed.
    static let knownEditors: [(id: String, name: String)] = [
        ("com.todesktop.230313mzl4w4u92", "Cursor"), ("com.microsoft.VSCode", "Visual Studio Code"),
        ("dev.zed.Zed", "Zed"), ("com.sublimetext.4", "Sublime Text"), ("com.barebones.bbedit", "BBEdit"),
        ("com.panic.Nova", "Nova"), ("com.apple.dt.Xcode", "Xcode"), ("com.apple.TextEdit", "TextEdit"),
    ]

    var installedEditors: [(id: String, name: String)] {
        Self.knownEditors.filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.id) != nil }
    }

    /// Opens a file with the preferred editor (or the system default).
    func openFile(_ url: URL) {
        if !preferredEditor.isEmpty,
           let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: preferredEditor) {
            NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    /// Saves an edited file (from the preview), with a backup.
    func saveFile(_ text: String, to url: URL) -> Bool {
        var session = backups.startSession(label: tr("Edit · {1}", url.lastPathComponent))
        do {
            if FileManager.default.fileExists(atPath: url.path) { try session.backup(url) }
            try text.write(to: url, atomically: true, encoding: .utf8)
            showToast(tr("Saved. Backup in Settings › Backups."))
            rescanAll()
            return true
        } catch {
            showToast(tr("Error: {1}", error.localizedDescription), isError: true)
            return false
        }
    }

    // MARK: - Marketplace

    let marketplaceCache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appending(path: "it.brokenice.agentdeck/marketplace")

    @ObservationIgnored private var githubClient: GitHubClient?

    /// Shared GitHub client (token from the Keychain or `gh`, if available).
    var github: GitHubClient {
        if let githubClient { return githubClient }
        let client = GitHubClient(token: GitHubAuth.token(allowGH: useGHToken)?.token, cacheDirectory: marketplaceCache)
        githubClient = client
        return client
    }

    func resetGitHubClient() {
        githubClient = nil
    }

    var githubAccessDescription: String {
        switch GitHubAuth.token(allowGH: useGHToken)?.source {
        case .keychain?: tr("Using the token saved in the Keychain")
        case .ghCLI?: tr("Using the GitHub CLI (gh) login")
        case nil: tr("No token: public sources only, about 60 listings per hour (file contents aren't limited)")
        }
    }

    var skillSources: [GitHubRef] { state.skillSources }

    func addSkillSource(_ text: String) -> Bool {
        guard let ref = GitHubRef.parse(text) else {
            showToast(tr("Not a GitHub repository: use owner/repo or a github.com link"), isError: true)
            return false
        }
        guard !state.skillSources.contains(ref) else { return false }
        state.skillSources.append(ref)
        save()
        return true
    }

    func removeSkillSource(_ ref: GitHubRef) {
        state.skillSources.removeAll { $0 == ref }
        save()
    }

    func clearMarketplaceCache() {
        try? FileManager.default.removeItem(at: marketplaceCache)
        resetGitHubClient()
        showToast(tr("Marketplace cache cleared"))
    }

    /// Whether an item with this kind and name already exists somewhere (shown as "Installed").
    func isInstalled(kind: ItemKind, name: String) -> Bool {
        allItems.contains { $0.kind == kind && $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    // MARK: - Skills CLI and the shared .agents folder

    /// Scopes with a shared `.agents/skills` folder or a `skills` lock file.
    var agentsScopes: [Scope] {
        allScopes.filter { agentsInventories[$0] != nil }
    }

    /// The Skills CLI section is shown when the CLI was used on this Mac or a shared folder exists.
    var showsSkillsCLI: Bool {
        skillsCLI != nil || !agentsScopes.isEmpty
    }

    var agentsSkillCount: Int {
        agentsInventories.values.reduce(0) { $0 + $1.count }
    }

    func claudeReadsAgents(_ scope: Scope) -> Bool {
        state.claudeReadsAgents[scope.id] ?? false
    }

    /// Turns on/off Claude Code reading the shared folder of `scope`: on links every skill into
    /// `.claude/skills` (and keeps the links in sync at every refresh), off removes only those links.
    func setClaudeReadsAgents(_ scope: Scope, _ enabled: Bool) {
        let source = SkillsCLI.skillsFolder(for: scope, home: home)
        let destination = SkillsCLI.claudeFolder(for: scope, home: home)
        state.claudeReadsAgents[scope.id] = enabled ? true : nil
        save()
        do {
            if enabled {
                let result = try AgentsLinker.sync(source: source, destination: destination)
                var message = trCount(result.created.count, one: "Claude Code now sees 1 skill from .agents",
                                      other: "Claude Code now sees {1} skills from .agents")
                if !result.conflicts.isEmpty {
                    message += " " + tr("· skipped (same name already in .claude/skills): {1}",
                                        result.conflicts.joined(separator: ", "))
                }
                showToast(message)
            } else {
                var session = backups.startSession(label: tr("Claude Code stops reading .agents · {1}", title(for: scope)))
                let removed = try AgentsLinker.unlinkAll(source: source, destination: destination, session: &session)
                showToast(trCount(removed.count, one: "Removed 1 link. Backup in Settings › Backups.",
                                  other: "Removed {1} links. Backup in Settings › Backups."))
            }
        } catch {
            showToast(tr("Error: {1}", error.localizedDescription), isError: true)
        }
        rescanAll()
    }

    /// Finds the CLI, keeps Claude Code's links up to date where turned on, and lists the shared skills.
    private func syncAgentsLinks() {
        skillsCLI = SkillsCLI.installation(home: home)
        var created = 0
        for scope in allScopes where claudeReadsAgents(scope) {
            let source = SkillsCLI.skillsFolder(for: scope, home: home)
            guard FileManager.default.fileExists(atPath: source.path) else { continue }
            let result = try? AgentsLinker.sync(source: source, destination: SkillsCLI.claudeFolder(for: scope, home: home))
            created += result?.created.count ?? 0
        }
        var inventories: [Scope: [SkillsCLI.Entry]] = [:]
        for scope in allScopes where SkillsCLI.isUsed(in: scope, home: home) {
            inventories[scope] = SkillsCLI.inventory(scope: scope, home: home)
        }
        agentsInventories = inventories
        if created > 0 {
            showToast(trCount(created, one: "Linked 1 new .agents skill for Claude Code",
                              other: "Linked {1} new .agents skills for Claude Code"))
        }
    }

    /// The installed item matching a skill of the shared folder (to open its detail page).
    func item(for entry: SkillsCLI.Entry) -> ConfigItem? {
        allItems.first { $0.kind == .skill && $0.fileURL.standardizedFileURL == entry.url.standardizedFileURL }
    }

    /// Runs a command in a new Terminal window (the shell stays open afterwards).
    func runInTerminal(_ command: String, title: String) -> Bool {
        do {
            let script = try AgentLauncher.scriptFile(command: command, title: title)
            if let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
                NSWorkspace.shared.open([script], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
            } else {
                NSWorkspace.shared.open(script)
            }
            return true
        } catch {
            showToast(tr("Error: {1}", error.localizedDescription), isError: true)
            return false
        }
    }

    func runSkillsCLI(_ action: SkillsCLI.Action, scope: Scope) {
        let command = SkillsCLI.command(action, scope: scope, installation: skillsCLI)
        if runInTerminal(command, title: "skills") {
            showToast(tr("Opened in Terminal. Refresh when it's done."))
        }
    }

    // MARK: - Misc

    func showToast(_ text: String, isError: Bool = false) {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) {
            toast = ToastMessage(text: text, isError: isError)
        }
    }

    func reveal(_ url: URL) {
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.open(url.deletingLastPathComponent())
        }
    }

    func open(_ item: ConfigItem) {
        let url = item.isDirectory ? (item.resolvedURL ?? item.fileURL).appending(path: "SKILL.md") : item.fileURL
        openFile(url)
    }

    private func save() {
        do {
            try store.save(state)
        } catch {
            showToast(tr("Couldn't save settings: {1}", error.localizedDescription), isError: true)
        }
    }
}
