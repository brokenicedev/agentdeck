import Foundation

/// Connectors listed on claude.com/marketplace that are **not** in the official MCP registry
/// (hosted MCP endpoints and Claude Desktop `.mcpb` extensions).
public struct ClaudeConnector: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// Remote MCP hosted by Anthropic or a partner (streamable HTTP).
        case hosted
        /// Local server shipped as a Claude Desktop extension (`.mcpb`).
        case desktopExtension
    }

    public var id: String
    public var name: String
    public var summary: String?
    public var kind: Kind
  /// Direct download of a release `.mcpb` (includes `node_modules`).
    public var mcpbDownloadURL: String?
    public var repositoryURL: String?
    public var remoteURL: String?
    public var searchTerms: [String]

    public init(id: String, name: String, summary: String?, kind: Kind,
                mcpbDownloadURL: String? = nil, repositoryURL: String? = nil,
                remoteURL: String? = nil, searchTerms: [String] = []) {
        self.id = id
        self.name = name
        self.summary = summary
        self.kind = kind
        self.mcpbDownloadURL = mcpbDownloadURL
        self.repositoryURL = repositoryURL
        self.remoteURL = remoteURL
        self.searchTerms = searchTerms
    }

    public func matches(query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return true }
        let haystack = ([name, summary ?? ""] + searchTerms + [id]).joined(separator: " ").lowercased()
        return trimmed.lowercased().split(whereSeparator: \.isWhitespace).allSatisfy { haystack.contains($0) }
    }

    /// Claude Code–style MCP configuration for install.
    public func configuration(extensionRoot: URL? = nil) -> JSONObject {
        switch kind {
        case .hosted:
            guard let url = remoteURL?.trimmingCharacters(in: .whitespaces), !url.isEmpty else { return JSONObject() }
            return JSONObject([
                .init(key: "type", value: .string("http")),
                .init(key: "url", value: .string(url)),
            ])
        case .desktopExtension:
            guard let root = extensionRoot else { return JSONObject() }
            let entry = root.appending(path: "server/index.js").path
            return JSONObject([
                .init(key: "command", value: .string("node")),
                .init(key: "args", value: .array([.string(entry)])),
            ])
        }
    }

    /// Suggested config key in `mcpServers`.
    public var configName: String {
        name.replacingOccurrences(of: " ", with: "-").lowercased()
    }
}

public enum ClaudeConnectorsCatalog {
    /// Shown in Marketplace alongside the MCP registry (Claude’s official directory).
    public static let defaultConnectors: [ClaudeConnector] = [
        ClaudeConnector(
            id: "claude.spark",
            name: "Spark",
            summary: "Connect Claude to Spark Mail: inbox, calendars, meetings, and contacts (Spark Desktop + CLI must be running).",
            kind: .desktopExtension,
            mcpbDownloadURL: "https://github.com/readdle/spark-claude-extension/releases/latest/download/Spark.mcpb",
            repositoryURL: "https://github.com/readdle/spark-claude-extension",
            searchTerms: ["spark", "readdle", "email", "mail", "inbox", "calendar"]
        ),
        ClaudeConnector(
            id: "claude.microsoft365",
            name: "Microsoft 365",
            summary: "Microsoft 365 through Claude’s hosted connector.",
            kind: .hosted,
            remoteURL: "https://microsoft365.mcp.claude.com/mcp",
            searchTerms: ["microsoft", "office", "outlook", "teams", "365"]
        ),
        ClaudeConnector(
            id: "claude.gmail",
            name: "Gmail",
            summary: "Gmail through Claude’s hosted connector.",
            kind: .hosted,
            remoteURL: "https://gmailmcp.googleapis.com/mcp/v1",
            searchTerms: ["gmail", "google", "mail"]
        ),
        ClaudeConnector(
            id: "claude.google-calendar",
            name: "Google Calendar",
            summary: "Google Calendar through Claude’s hosted connector.",
            kind: .hosted,
            remoteURL: "https://calendarmcp.googleapis.com/mcp/v1",
            searchTerms: ["google", "calendar", "gcal"]
        ),
        ClaudeConnector(
            id: "claude.google-drive",
            name: "Google Drive",
            summary: "Google Drive through Claude’s hosted connector.",
            kind: .hosted,
            remoteURL: "https://drivemcp.googleapis.com/mcp/v1",
            searchTerms: ["google", "drive", "gdrive"]
        ),
        ClaudeConnector(
            id: "claude.notion",
            name: "Notion",
            summary: "Notion through Claude’s hosted connector.",
            kind: .hosted,
            remoteURL: "https://mcp.notion.com/mcp",
            searchTerms: ["notion", "notes", "wiki"]
        ),
        ClaudeConnector(
            id: "claude.canva",
            name: "Canva",
            summary: "Canva through Claude’s hosted connector.",
            kind: .hosted,
            remoteURL: "https://mcp.canva.com/mcp",
            searchTerms: ["canva", "design"]
        ),
    ]

    public static func matching(_ query: String, in list: [ClaudeConnector] = defaultConnectors) -> [ClaudeConnector] {
        list.filter { $0.matches(query: query) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

/// One row in the MCP marketplace tab (registry or Claude directory).
public struct MarketplaceMCPServer: Identifiable, Hashable, Sendable {
    public var id: String
    public var displayName: String
    public var subtitle: String?
    public var summary: String?
    public var sourceLabel: String
    public var websiteURL: String?
    public var registry: RegistryServer?
    public var claude: ClaudeConnector?

    public init(registry: RegistryServer) {
        id = "registry:\(registry.id)"
        displayName = registry.displayName
        subtitle = registry.name
        summary = registry.summary
        sourceLabel = "MCP Registry"
        websiteURL = registry.websiteURL ?? registry.repositoryURL
        self.registry = registry
        claude = nil
    }

    public init(claude: ClaudeConnector) {
        id = "claude:\(claude.id)"
        displayName = claude.name
        subtitle = claude.kind == .hosted ? tr("Claude hosted connector") : tr("Claude Desktop extension")
        summary = claude.summary
        sourceLabel = tr("Claude Marketplace")
        websiteURL = claude.repositoryURL
        self.claude = claude
        registry = nil
    }

    public var configName: String {
        registry?.configName ?? claude?.configName ?? displayName
    }

    public func configuration(extensionRoot: URL? = nil) -> JSONObject {
        if let registry { return registry.configuration() }
        if let claude { return claude.configuration(extensionRoot: extensionRoot) }
        return JSONObject()
    }
}