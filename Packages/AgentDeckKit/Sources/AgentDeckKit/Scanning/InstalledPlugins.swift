import Foundation

/// Plugins installed in Claude Code (`~/.claude/plugins/installed_plugins.json`).
/// Their skills, agents, commands and MCP servers are read like any other location, read-only:
/// Claude Code installs, updates and removes them with `/plugin`.
public enum InstalledPlugins {
    public struct Entry: Hashable, Sendable {
        /// `name@marketplace`.
        public var id: String
        public var installPath: URL
        /// Global for `user` installs; the project for `project` and `local` ones.
        public var scope: Scope
    }

    public static func entries(home: URL) -> [Entry] {
        let file = home.appending(path: ".claude/plugins/installed_plugins.json")
        guard let data = try? Data(contentsOf: file),
              let plugins = (try? JSONValue.parse(data))?["plugins"]?.objectValue else { return [] }
        return plugins.entries.flatMap { plugin -> [Entry] in
            (plugin.value.arrayValue ?? []).compactMap { install in
                guard let path = install["installPath"]?.stringValue else { return nil }
                let scope: Scope
                switch install["scope"]?.stringValue ?? "user" {
                case "user": scope = .global
                default:
                    guard let project = install["projectPath"]?.stringValue else { return nil }
                    scope = .project(project)
                }
                return Entry(id: plugin.key, installPath: URL(fileURLWithPath: path), scope: scope)
            }
        }
    }

    /// Locations of the plugins installed for `scope` (only those that exist).
    public static func locations(scope: Scope, home: URL) -> [SourceLocation] {
        let fm = FileManager.default
        return entries(home: home).filter { $0.scope == scope }.flatMap { entry -> [SourceLocation] in
            func location(_ relative: String, _ kind: ItemKind, _ format: SourceFormat, keyPath: [String] = []) -> SourceLocation? {
                let url = entry.installPath.appending(path: relative)
                guard fm.fileExists(atPath: url.path) else { return nil }
                var location = SourceLocation(
                    url: url, keyPath: keyPath, kind: kind, format: format, scope: scope,
                    owner: .claudeCode, readers: [.claudeCode], origins: [.claudeCode: .native],
                    readOnly: true, label: nil
                )
                location.plugin = entry.id
                return location
            }
            // `.mcp.json` is either `{"mcpServers": {…}}` or the servers map itself.
            let mcpFile = entry.installPath.appending(path: ".mcp.json")
            let wrapped = (try? Data(contentsOf: mcpFile)).flatMap { try? JSONValue.parse($0) }?["mcpServers"] != nil
            return [
                location("skills", .skill, .skillsDirectory),
                location("agents", .agent, .markdownDirectory),
                location("commands", .command, .markdownDirectory),
                location(".mcp.json", .mcp, .mcpJSON, keyPath: wrapped ? ["mcpServers"] : []),
            ].compactMap { $0 }
        }
    }
}
