import Foundation

// MARK: - Claude Code plugins

/// A plugin offered by Claude Code's `/plugin` (official marketplace, plugin directory or a marketplace the user added).
/// Its skills and MCP servers can be installed for any tool; the whole plugin installs through Claude Code.
public struct ClaudePlugin: Hashable, Identifiable, Sendable {
    public enum Channel: Hashable, Sendable {
        /// `anthropics/claude-plugins-official`, read from GitHub.
        case official
        /// Anthropic's plugin directory, from the copy Claude Code keeps on disk.
        case directory
        /// A marketplace added in Claude Code (`/plugin marketplace add`).
        case marketplace(String)

        public var label: String {
            switch self {
            case .official: tr("Claude · Official")
            case .directory: tr("Claude · Directory")
            case .marketplace(let name): name
            }
        }
    }

    /// Where the plugin's files are.
    public enum Location: Hashable, Sendable {
        /// Repository folder; `branch` can also be a tag or a commit.
        case github(GitHubRef, branch: String?)
        case local(URL)
    }

    public var channel: Channel
    /// Name used by `claude plugin install`.
    public var name: String
    public var displayName: String
    public var summary: String?
    public var category: String?
    public var author: String?
    /// Reviewed by Anthropic (directory) or part of the official marketplace.
    public var isReviewed: Bool
    /// Nil when the plugin isn't on GitHub or on disk (npm, commands…): only Claude Code can install it.
    public var location: Location?
    /// Skill folders declared by the marketplace entry (relative to the plugin root).
    public var declaredSkills: [String]
    /// MCP servers declared inline by the marketplace entry.
    public var declaredMCPServers: JSONObject?
    public var homepage: String?

    public var id: String { "\(channel.label)/\(name)" }

    /// Argument for `claude plugin install`.
    public var installArgument: String {
        switch channel {
        case .official: "\(name)@\(ClaudePluginCatalog.officialMarketplaceName)"
        case .directory: name
        case .marketplace(let marketplace): "\(name)@\(marketplace)"
        }
    }

    public var webURL: URL? {
        if let homepage, let url = URL(string: homepage) { return url }
        if case .github(let ref, let branch) = location {
            let tree = ref.path.map { "/tree/\(branch ?? "HEAD")/\($0)" } ?? ""
            return URL(string: "https://github.com/\(ref.owner)/\(ref.repo)\(tree)")
        }
        return nil
    }
}

/// What a plugin contains that AgentDeck can install on its own.
public struct ClaudePluginContents: Sendable {
    public struct Server: Hashable, Sendable {
        public var name: String
        public var config: JSONObject
    }

    public var skills: [MarketplaceSkill] = []
    /// Local skill folders (plugins of a marketplace on disk).
    public var localSkills: [URL] = []
    public var servers: [Server] = []
    /// Servers that run files of the plugin (`${CLAUDE_PLUGIN_ROOT}`): they only work inside Claude Code.
    public var pluginOnlyServers: [String] = []

    public var skillCount: Int { skills.count + localSkills.count }

    public init() {}
}

public enum ClaudePluginCatalog {
    public static let officialMarketplace = GitHubRef(owner: "anthropics", repo: "claude-plugins-official")
    public static let officialMarketplaceName = "claude-plugins-official"

    // MARK: Lists

    /// The official marketplace, always read from GitHub (cached with ETags).
    public static func official(client: GitHubClient) async throws -> [ClaudePlugin] {
        let branch = try await client.defaultBranch(officialMarketplace)
        let data = try await client.raw(officialMarketplace, branch: branch, path: ".claude-plugin/marketplace.json")
        return try plugins(fromMarketplace: data, channel: .official,
                           base: .github(officialMarketplace, branch: branch))
    }

    /// Marketplaces added in Claude Code, read from the copies Claude Code keeps in `~/.claude/plugins/marketplaces`.
    public static func addedMarketplaces(home: URL) -> [ClaudePlugin] {
        let file = home.appending(path: ".claude/plugins/known_marketplaces.json")
        guard let data = try? Data(contentsOf: file), let root = try? JSONValue.parse(data).objectValue else { return [] }
        var result: [ClaudePlugin] = []
        for entry in root.entries where entry.key != officialMarketplaceName {
            guard let install = entry.value["installLocation"]?.stringValue else { continue }
            let folder = URL(fileURLWithPath: install)
            guard let manifest = try? Data(contentsOf: folder.appending(path: ".claude-plugin/marketplace.json")) else { continue }
            result += (try? plugins(fromMarketplace: manifest, channel: .marketplace(entry.key), base: .local(folder))) ?? []
        }
        return result
    }

    /// Anthropic's plugin directory, from the copy Claude Code keeps up to date.
    public static func directory(home: URL) -> [ClaudePlugin] {
        let file = home.appending(path: ".claude/plugins/plugin-directory-cache-v2.json")
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? directory(from: data)) ?? []
    }

    static func directory(from data: Data) throws -> [ClaudePlugin] {
        let root = try JSONValue.parse(data)
        let names = root["entryNames"]?.objectValue
        return (root["listings"]?.arrayValue ?? []).compactMap { listing in
            guard let id = listing["id"]?.stringValue,
                  let displayName = listing["name"]?.stringValue else { return nil }
            let surfaces = listing["surfaces"]?.arrayValue?.compactMap(\.stringValue) ?? []
            guard surfaces.isEmpty || surfaces.contains("claude_code") else { return nil }
            let installName = names?[id]?.stringValue ?? displayName
            var location: ClaudePlugin.Location?
            let repository = listing["source"]?["repository"]
            if let url = repository?["url"]?.stringValue, var ref = githubRef(fromURL: url) {
                ref.path = repository?["path"]?.stringValue.flatMap(cleanPath)
                location = .github(ref, branch: repository?["reviewed_commit"]?.stringValue)
            }
            return ClaudePlugin(
                channel: .directory, name: installName, displayName: displayName,
                summary: listing["summary"]?.stringValue, category: nil, author: nil,
                isReviewed: listing["checks"]?["review"]?["state"]?.stringValue == "done",
                location: location, declaredSkills: [], declaredMCPServers: nil,
                homepage: nil
            )
        }
    }

    /// Plugins of a `marketplace.json`. `base` is where the marketplace itself is (for relative sources).
    static func plugins(fromMarketplace data: Data, channel: ClaudePlugin.Channel, base: ClaudePlugin.Location) throws -> [ClaudePlugin] {
        let root = try JSONValue.parse(data)
        let pluginRoot = root["metadata"]?["pluginRoot"]?.stringValue.flatMap(cleanPath)
        return (root["plugins"]?.arrayValue ?? []).compactMap { entry in
            guard let name = entry["name"]?.stringValue else { return nil }
            let author = entry["author"]?["name"]?.stringValue ?? entry["author"]?.stringValue
            return ClaudePlugin(
                channel: channel, name: name,
                displayName: entry["displayName"]?.stringValue ?? name,
                summary: entry["description"]?.stringValue,
                category: entry["category"]?.stringValue, author: author,
                isReviewed: channel == .official,
                location: location(of: entry["source"], base: base, pluginRoot: pluginRoot),
                declaredSkills: (entry["skills"]?.arrayValue ?? []).compactMap { $0.stringValue.flatMap(cleanPath) },
                declaredMCPServers: entry["mcpServers"]?.objectValue,
                homepage: entry["homepage"]?.stringValue
            )
        }
    }

    /// Resolves a plugin `source` of a marketplace entry.
    static func location(of source: JSONValue?, base: ClaudePlugin.Location, pluginRoot: String?) -> ClaudePlugin.Location? {
        guard let source else { return nil }
        if let relative = source.stringValue {
            var path = cleanPath(relative) ?? ""
            if !relative.hasPrefix("./"), let pluginRoot { path = join(pluginRoot, path) }
            switch base {
            case .github(var ref, let branch):
                ref.path = path.isEmpty ? ref.path : join(ref.path ?? "", path)
                return .github(ref, branch: branch)
            case .local(let folder):
                return .local(path.isEmpty ? folder : folder.appending(path: path))
            }
        }
        let commit = source["sha"]?.stringValue ?? source["ref"]?.stringValue
        switch source["source"]?.stringValue {
        case "github":
            guard let repo = source["repo"]?.stringValue, let ref = GitHubRef.parse(repo) else { return nil }
            return .github(GitHubRef(owner: ref.owner, repo: ref.repo, path: source["path"]?.stringValue.flatMap(cleanPath)), branch: commit)
        case "url", "git", "git-subdir":
            guard let url = source["url"]?.stringValue, var ref = githubRef(fromURL: url) else { return nil }
            ref.path = source["path"]?.stringValue.flatMap(cleanPath)
            return .github(ref, branch: commit)
        default:
            // npm, pip, commands…: nothing AgentDeck can read.
            return nil
        }
    }

    /// Plugins installed in Claude Code, as `name@marketplace` (from `installed_plugins.json`).
    public static func installedIDs(home: URL) -> Set<String> {
        let file = home.appending(path: ".claude/plugins/installed_plugins.json")
        guard let data = try? Data(contentsOf: file),
              let plugins = (try? JSONValue.parse(data))?["plugins"]?.objectValue else { return [] }
        return Set(plugins.keys)
    }

    /// Whether `plugin` is among `installedIDs`. Directory plugins are matched by name.
    public static func isInstalled(_ plugin: ClaudePlugin, in installedIDs: Set<String>) -> Bool {
        if case .directory = plugin.channel {
            return installedIDs.contains { $0 == plugin.name || $0.hasPrefix(plugin.name + "@") }
        }
        return installedIDs.contains(plugin.installArgument)
    }

    /// Every channel: official (GitHub), then added marketplaces and the directory (from disk).
    /// Directory entries already offered by a marketplace are left out. Errors of the official channel are returned apart.
    public static func all(home: URL, client: GitHubClient) async -> (plugins: [ClaudePlugin], officialError: Error?) {
        var plugins: [ClaudePlugin] = []
        var officialError: Error?
        do {
            plugins = try await official(client: client)
        } catch {
            officialError = error
        }
        let local = await Task.detached(priority: .userInitiated) {
            (addedMarketplaces(home: home), directory(home: home))
        }.value
        plugins += local.0
        let known = Set(plugins.map(\.name))
        plugins += local.1.filter { !known.contains($0.name) }
        return (plugins, officialError)
    }

    // MARK: Contents

    /// Skills and MCP servers of a plugin. One GitHub API request for the tree, the rest from raw URLs.
    public static func contents(of plugin: ClaudePlugin, client: GitHubClient) async throws -> ClaudePluginContents {
        var contents = ClaudePluginContents()
        if let declared = plugin.declaredMCPServers { add(servers: declared, to: &contents) }
        switch plugin.location {
        case .none:
            break
        case .local(let folder):
            localContents(folder, declaredSkills: plugin.declaredSkills, into: &contents)
        case .github(let ref, let requestedBranch):
            let repository = GitHubRef(owner: ref.owner, repo: ref.repo)
            let branch: String
            if let requestedBranch { branch = requestedBranch } else { branch = try await client.defaultBranch(repository) }
            let tree = try await client.tree(repository, branch: branch)
            let root = ref.path ?? ""
            func inRoot(_ path: String) -> String { root.isEmpty ? path : root + "/" + path }

            var skillFolders = Set(plugin.declaredSkills.map(inRoot))
            for entry in tree where entry.isFile && entry.path.hasSuffix("SKILL.md") {
                let folder = (entry.path as NSString).deletingLastPathComponent
                if folder == root || folder.hasPrefix(inRoot("skills") + "/") { skillFolders.insert(folder) }
            }
            for folder in skillFolders.sorted() {
                let files = tree.filter { $0.isFile && (folder.isEmpty || $0.path.hasPrefix(folder + "/")) }.map(\.path)
                guard files.contains(folder.isEmpty ? "SKILL.md" : folder + "/SKILL.md") else { continue }
                let name = folder.isEmpty ? ref.repo : (folder as NSString).lastPathComponent
                contents.skills.append(MarketplaceSkill(source: repository, branch: branch, path: folder,
                                                        name: name, summary: plugin.summary, files: files))
            }

            let paths = Set(tree.filter(\.isFile).map(\.path))
            if paths.contains(inRoot(".mcp.json")),
               let data = try? await client.raw(repository, branch: branch, path: inRoot(".mcp.json")) {
                add(mcpFile: data, to: &contents)
            }
            if paths.contains(inRoot(".claude-plugin/plugin.json")),
               let data = try? await client.raw(repository, branch: branch, path: inRoot(".claude-plugin/plugin.json")),
               let manifest = try? JSONValue.parse(data) {
                if let inline = manifest["mcpServers"]?.objectValue {
                    add(servers: inline, to: &contents)
                } else if let file = manifest["mcpServers"]?.stringValue.flatMap(cleanPath), paths.contains(inRoot(file)),
                          let data = try? await client.raw(repository, branch: branch, path: inRoot(file)) {
                    add(mcpFile: data, to: &contents)
                }
            }
        }
        return contents
    }

    static func localContents(_ folder: URL, declaredSkills: [String], into contents: inout ClaudePluginContents) {
        let fm = FileManager.default
        var skillFolders = declaredSkills.map { folder.appending(path: $0) }
        if fm.fileExists(atPath: folder.appending(path: "SKILL.md").path) { skillFolders.append(folder) }
        let skillsDirectory = folder.appending(path: "skills")
        if let enumerator = fm.enumerator(at: skillsDirectory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            while let url = enumerator.nextObject() as? URL {
                if url.lastPathComponent == "SKILL.md" { skillFolders.append(url.deletingLastPathComponent()) }
            }
        }
        var seen = Set<String>()
        contents.localSkills = skillFolders.filter {
            fm.fileExists(atPath: $0.appending(path: "SKILL.md").path) && seen.insert($0.standardizedFileURL.path).inserted
        }
        if let data = try? Data(contentsOf: folder.appending(path: ".mcp.json")) { add(mcpFile: data, to: &contents) }
        if let data = try? Data(contentsOf: folder.appending(path: ".claude-plugin/plugin.json")),
           let manifest = try? JSONValue.parse(data) {
            if let inline = manifest["mcpServers"]?.objectValue {
                add(servers: inline, to: &contents)
            } else if let file = manifest["mcpServers"]?.stringValue.flatMap(cleanPath),
                      let data = try? Data(contentsOf: folder.appending(path: file)) {
                add(mcpFile: data, to: &contents)
            }
        }
    }

    /// `.mcp.json`: either `{"mcpServers": {…}}` or the servers map itself.
    static func add(mcpFile data: Data, to contents: inout ClaudePluginContents) {
        guard let root = try? JSONValue.parse(data) else { return }
        if let servers = root["mcpServers"]?.objectValue {
            add(servers: servers, to: &contents)
        } else if let servers = root.objectValue {
            add(servers: servers, to: &contents)
        }
    }

    static func add(servers: JSONObject, to contents: inout ClaudePluginContents) {
        for entry in servers.entries {
            guard let config = entry.value.objectValue,
                  config["command"] != nil || config["url"] != nil,
                  !contents.servers.contains(where: { $0.name == entry.key }),
                  !contents.pluginOnlyServers.contains(entry.key) else { continue }
            if JSONValue.object(config).serialized().contains("CLAUDE_PLUGIN_ROOT") {
                contents.pluginOnlyServers.append(entry.key)
            } else {
                contents.servers.append(.init(name: entry.key, config: config))
            }
        }
    }

    // MARK: Helpers

    static func githubRef(fromURL url: String) -> GitHubRef? {
        guard url.contains("github.com"), let ref = GitHubRef.parse(url) else { return nil }
        return GitHubRef(owner: ref.owner, repo: ref.repo)
    }

    /// `./plugins/x/` → `plugins/x`; empty → nil.
    static func cleanPath(_ path: String) -> String? {
        var value = path.trimmingCharacters(in: .whitespaces)
        while value.hasPrefix("./") { value.removeFirst(2) }
        while value.hasPrefix("/") { value.removeFirst() }
        while value.hasSuffix("/") { value.removeLast() }
        return value.isEmpty || value == "." ? nil : value
    }

    static func join(_ base: String, _ path: String) -> String {
        [base, path].filter { !$0.isEmpty }.joined(separator: "/")
    }
}
