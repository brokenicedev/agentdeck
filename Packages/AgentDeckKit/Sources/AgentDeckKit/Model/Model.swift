import Foundation

// MARK: - Tool

/// An AI assistant that can be installed on the Mac.
public enum ToolID: String, Codable, CaseIterable, Sendable, Identifiable, Comparable {
    case claudeCode
    case cursor
    case codex
    case claudeDesktop

    public var id: String { rawValue }

    /// Product names: never translated.
    public var displayName: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .cursor: "Cursor"
        case .codex: "Codex"
        case .claudeDesktop: "Claude Desktop"
        }
    }

    public static func < (lhs: ToolID, rhs: ToolID) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }

    /// Installed only when its app or CLI is on the Mac. Its configuration folder alone isn't enough:
    /// deleting an app leaves its files in the home folder.
    public func isInstalled(home: URL) -> Bool {
        presence(home: home) == .installed
    }

    public func presence(home: URL) -> ToolPresence {
        if hasAppOrCLI(home: home) { return .installed }
        let fm = FileManager.default
        return configPaths.contains { fm.fileExists(atPath: home.appending(path: $0).path) } ? .configOnly : .absent
    }

    /// Files the tool leaves in the home folder (relative paths).
    var configPaths: [String] {
        switch self {
        case .claudeCode: [".claude", ".claude.json"]
        case .cursor: [".cursor"]
        case .codex: [".codex"]
        case .claudeDesktop: ["Library/Application Support/Claude/claude_desktop_config.json"]
        }
    }

    private func hasAppOrCLI(home: URL) -> Bool {
        let fm = FileManager.default
        func app(_ name: String) -> Bool {
            fm.fileExists(atPath: "/Applications/\(name).app") || fm.fileExists(atPath: home.appending(path: "Applications/\(name).app").path)
        }
        func cli(_ names: [String]) -> Bool {
            AgentLauncher.findExecutable(names: names, home: home) != nil
        }
        /// An extension of VS Code or Cursor that bundles the tool.
        func editorExtension(_ prefix: String) -> Bool {
            [".vscode/extensions", ".cursor/extensions"].contains { folder in
                let names = (try? fm.contentsOfDirectory(atPath: home.appending(path: folder).path)) ?? []
                return names.contains { $0.hasPrefix(prefix) }
            }
        }
        switch self {
        case .claudeCode:
            // Claude Desktop includes Claude Code.
            return cli(["claude"]) || app("Claude") || editorExtension("anthropic.claude-code-")
        case .cursor:
            return app("Cursor") || cli(["cursor-agent"])
        case .codex:
            return app("Codex") || cli(["codex"]) || editorExtension("openai.chatgpt-")
        case .claudeDesktop:
            return app("Claude")
        }
    }
}

/// Whether a tool is on this Mac.
public enum ToolPresence: Sendable, Equatable {
    /// Its app or CLI is installed.
    case installed
    /// Only the files it left behind (e.g. after deleting the app).
    case configOnly
    case absent
}

// MARK: - Item kinds

public enum ItemKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case skill
    case mcp
    case rule
    case instruction
    case agent
    case command

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .mcp: tr("MCP Servers")
        case .skill: tr("Skills")
        case .rule: tr("Rules")
        case .instruction: tr("Instructions")
        case .agent: tr("Agents")
        case .command: tr("Commands")
        }
    }

    public var singular: String {
        switch self {
        case .mcp: tr("MCP server")
        case .skill: tr("Skill")
        case .rule: tr("Rule")
        case .instruction: tr("Instructions file")
        case .agent: tr("Agent")
        case .command: tr("Command")
        }
    }

    public var lowercasedPlural: String {
        switch self {
        case .mcp: tr("MCP servers")
        case .skill: tr("skills")
        case .rule: tr("rules")
        case .instruction: tr("instructions")
        case .agent: tr("agents")
        case .command: tr("commands")
        }
    }
}

// MARK: - Scope

public enum Scope: Hashable, Sendable, Codable, Identifiable {
    case global
    case project(String)

    public var id: String {
        switch self {
        case .global: "global"
        case .project(let path): path
        }
    }

    public var ruleScope: RuleScope {
        switch self {
        case .global: .global
        case .project: .project
        }
    }

    public var isGlobal: Bool { self == .global }

    public var projectPath: String? {
        if case .project(let path) = self { return path }
        return nil
    }
}

public enum RuleScope: String, Codable, Sendable, CaseIterable {
    case global
    case project
}

// MARK: - Reads

public enum SourceFormat: String, Codable, Sendable, CaseIterable {
    /// JSON file with MCP servers under `keyPath`.
    case mcpJSON
    /// Codex `config.toml` with `[mcp_servers.*]` tables.
    case mcpTOML
    /// Folder with one sub-folder per skill, each with a `SKILL.md`.
    case skillsDirectory
    /// Folder of markdown files (`.md`/`.mdc`), possibly nested.
    case markdownDirectory
    /// Single file (e.g. `CLAUDE.md`, `AGENTS.md`).
    case file
}

public enum RuleOrigin: String, Codable, Sendable {
    /// Path the tool reads by default.
    case native
    /// Another tool's path that this tool can read (enable it if you configured it).
    case compat
    /// Added by the user.
    case custom

    public var displayName: String {
        switch self {
        case .native: tr("native")
        case .compat: tr("compatibility")
        case .custom: tr("custom")
        }
    }
}

/// "Tool X reads items of kind K from this path".
///
/// `path` may start with `~/` (home), `/` (absolute) or be relative to the project folder.
/// In `keyPath`, the `$PROJECT` placeholder is replaced with the project's absolute path.
public struct ReadRule: Codable, Hashable, Sendable, Identifiable {
    public var tool: ToolID
    public var kind: ItemKind
    public var scope: RuleScope
    public var path: String
    public var format: SourceFormat
    public var keyPath: [String]
    public var origin: RuleOrigin
    public var readOnly: Bool
    /// Whether it can be the default destination when copying an item to this tool.
    public var isCopyTarget: Bool
    public var label: String?
    public var enabledByDefault: Bool
    /// When `scope` is `.project`, limits the rule to these project roots. `nil` or empty = every added project.
    public var projectPaths: [String]?

    public init(
        tool: ToolID, kind: ItemKind, scope: RuleScope, path: String, format: SourceFormat,
        keyPath: [String] = [], origin: RuleOrigin = .native, readOnly: Bool = false,
        isCopyTarget: Bool = true, label: String? = nil, enabledByDefault: Bool = true,
        projectPaths: [String]? = nil
    ) {
        self.tool = tool
        self.kind = kind
        self.scope = scope
        self.path = path
        self.format = format
        self.keyPath = keyPath
        self.origin = origin
        self.readOnly = readOnly
        self.isCopyTarget = isCopyTarget
        self.label = label
        self.enabledByDefault = enabledByDefault
        self.projectPaths = projectPaths
    }

    public var id: String {
        let projects = projectPaths?.map { URL(fileURLWithPath: $0).standardizedFileURL.path }.sorted().joined(separator: "|") ?? "*"
        return "\(tool.rawValue)|\(scope.rawValue)|\(projects)|\(kind.rawValue)|\(path)|\(keyPath.joined(separator: "."))"
    }

    /// Whether this rule should run when scanning `target`.
    public func applies(to target: Scope) -> Bool {
        switch (scope, target) {
        case (.global, .global): return true
        case (.project, .project(let path)):
            guard let filter = projectPaths, !filter.isEmpty else { return true }
            let root = URL(fileURLWithPath: path).standardizedFileURL.path
            return filter.map { URL(fileURLWithPath: $0).standardizedFileURL.path }.contains(root)
        default: return false
        }
    }

    public func scopeSummary(projectName: (String) -> String) -> String {
        switch scope {
        case .global: return tr("global")
        case .project:
            if let projectPaths, !projectPaths.isEmpty {
                let names = projectPaths.prefix(3).map(projectName)
                let suffix = projectPaths.count > 3 ? tr(" +{1} more", String(projectPaths.count - 3)) : ""
                return names.joined(separator: ", ") + suffix
            }
            return tr("in every project")
        }
    }

    public func resolve(scope target: Scope, home: URL) -> SourceLocation? {
        guard applies(to: target) else { return nil }
        let base: URL
        switch (scope, target) {
        case (.global, .global): base = home
        case (.project, .project(let root)): base = URL(fileURLWithPath: root)
        default: return nil
        }
        let url: URL
        if path.hasPrefix("~/") {
            url = home.appending(path: String(path.dropFirst(2)))
        } else if path.hasPrefix("/") {
            url = URL(fileURLWithPath: path)
        } else {
            url = base.appending(path: path)
        }
        let resolvedKeyPath = keyPath.map { $0 == "$PROJECT" ? (target.projectPath ?? $0) : $0 }
        return SourceLocation(
            url: url.standardizedFileURL, keyPath: resolvedKeyPath, kind: kind, format: format,
            scope: target, owner: tool, readers: [tool], origins: [tool: origin],
            readOnly: readOnly, label: label
        )
    }
}

/// A concrete location on disk, with the list of tools that read it.
public struct SourceLocation: Hashable, Sendable, Identifiable {
    public var url: URL
    public var keyPath: [String]
    public var kind: ItemKind
    public var format: SourceFormat
    public var scope: Scope
    /// The tool the location belongs to (the one that reads it natively).
    public var owner: ToolID
    public var readers: [ToolID]
    public var origins: [ToolID: RuleOrigin]
    public var readOnly: Bool
    /// Short English label (e.g. "shared", "local"); translate with `tr` when shown.
    public var label: String?
    public var exists = false
    public var itemCount = 0
    /// Claude Code plugin the location belongs to (`name@marketplace`): read-only, managed with `/plugin`.
    public var plugin: String?

    public var id: String {
        "\(url.path)#\(keyPath.joined(separator: "."))#\(kind.rawValue)"
    }

    /// Read-only because it ships with the tool (not because it comes from a plugin).
    public var isBuiltIn: Bool { readOnly && plugin == nil }

    /// Plugin name without the marketplace.
    public var pluginName: String? { plugin.map { String($0.split(separator: "@").first ?? Substring($0)) } }

    /// Readable path: relative to the project, or abbreviated with `~`.
    public func displayPath(home: URL) -> String {
        var path = url.path
        if case .project(let root) = scope, path.hasPrefix(root + "/") {
            path = String(path.dropFirst(root.count + 1))
        } else if path.hasPrefix(home.path + "/") {
            path = "~/" + path.dropFirst(home.path.count + 1)
        }
        guard !keyPath.isEmpty else { return path }
        let keys = keyPath.map { $0.hasPrefix("/") ? tr("‹project›") : $0 }
        return path + " › " + keys.joined(separator: ".")
    }
}

// MARK: - Items

public struct MCPServer: Hashable, Sendable {
    public var name: String
    public var config: JSONObject

    public init(name: String, config: JSONObject) {
        self.name = name
        self.config = config
    }

    public var command: String? { config["command"]?.stringValue }
    public var url: String? { config["url"]?.stringValue ?? config["serverUrl"]?.stringValue }
    public var arguments: [String] { config["args"]?.arrayValue?.compactMap(\.stringValue) ?? [] }
    public var isRemote: Bool { url != nil }

    public static let secretKeys = ["env", "headers", "http_headers"]

    /// Values in env/headers that are not variable references (`${...}`).
    public var secretCount: Int {
        Self.secretKeys.reduce(0) { total, key in
            let values = config[key]?.objectValue?.entries.compactMap(\.value.stringValue) ?? []
            return total + values.filter { !$0.contains("${") }.count
        }
    }

    public var summary: String {
        if let url { return url }
        return ([command ?? ""] + arguments).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }
}

public enum ItemContent: Hashable, Sendable {
    case mcp(MCPServer)
    case text(String)
}

public struct ConfigItem: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var kind: ItemKind
    public var summary: String?
    public var location: SourceLocation
    /// File or folder of the item (for MCP servers: the configuration file).
    public var fileURL: URL
    public var isDirectory: Bool
    public var isSymlink: Bool
    public var resolvedURL: URL?
    public var content: ItemContent

    public var readers: [ToolID] { location.readers }

    public var text: String? {
        if case .text(let text) = content { return text }
        return nil
    }

    public var server: MCPServer? {
        if case .mcp(let server) = content { return server }
        return nil
    }
}

// MARK: - Projects

public struct Project: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var path: String
    public var addedAt: Date

    public init(id: UUID = UUID(), name: String, path: String, addedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.path = path
        self.addedAt = addedAt
    }

    public var scope: Scope { .project(path) }
    public var url: URL { URL(fileURLWithPath: path) }
}
