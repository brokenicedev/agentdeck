import Foundation

public struct ScanIssue: Hashable, Sendable, Identifiable {
    public var url: URL
    public var message: String
    public var id: String { url.path + message }
}

public struct ScanResult: Sendable {
    public var scope: Scope
    public var items: [ConfigItem]
    /// Every location checked, including those that don't exist.
    public var locations: [SourceLocation]
    public var issues: [ScanIssue]
    public var date: Date

    public func items(of kind: ItemKind) -> [ConfigItem] {
        items.filter { $0.kind == kind }
    }
}

/// Reads every item of a scope from disk. Pure function: safe to run in the background.
public enum Scanner {
    private static let maxTextSize = 1_000_000

    public static func scan(scope: Scope, rules: [ReadRule], installed: Set<ToolID>, home: URL) -> ScanResult {
        // 1. Group rules by physical location: several tools may read the same path.
        var locations: [String: SourceLocation] = [:]
        var order: [String] = []
        for rule in rules where installed.contains(rule.tool) && rule.applies(to: scope) {
            guard let location = rule.resolve(scope: scope, home: home) else { continue }
            let key = location.id
            if var existing = locations[key] {
                if !existing.readers.contains(rule.tool) { existing.readers.append(rule.tool) }
                existing.origins[rule.tool] = rule.origin
                // The owner is the tool that reads the location natively.
                if rule.origin == .native, existing.origins[existing.owner] != .native {
                    existing.owner = rule.tool
                }
                existing.readOnly = existing.readOnly || rule.readOnly
                existing.label = existing.label ?? rule.label
                locations[key] = existing
            } else {
                locations[key] = location
                order.append(key)
            }
        }

        // Skills, agents, commands and MCP servers of the plugins installed in Claude Code.
        if installed.contains(.claudeCode) {
            for location in InstalledPlugins.locations(scope: scope, home: home) where locations[location.id] == nil {
                locations[location.id] = location
                order.append(location.id)
            }
        }

        // 2. Read each location only once.
        var items: [ConfigItem] = []
        var issues: [ScanIssue] = []
        var checked: [SourceLocation] = []
        for key in order {
            guard var location = locations[key] else { continue }
            location.readers.sort()
            location.exists = FileManager.default.fileExists(atPath: location.url.path)
            if location.exists {
                do {
                    let found = try read(location)
                    location.itemCount = found.count
                    items.append(contentsOf: found.map { item in
                        var item = item
                        item.location = location
                        return item
                    })
                } catch {
                    issues.append(ScanIssue(url: location.url, message: "\(error)"))
                }
            }
            checked.append(location)
        }
        return ScanResult(scope: scope, items: items, locations: checked, issues: issues, date: Date())
    }

    // MARK: - Reading by format

    static func read(_ location: SourceLocation) throws -> [ConfigItem] {
        switch location.format {
        case .mcpJSON:
            let value = try JSONValue.parse(Data(contentsOf: location.url))
            return mcpItems(value.value(at: location.keyPath)?.objectValue, location: location)
        case .mcpTOML:
            let root = try MiniTOML.parse(String(contentsOf: location.url, encoding: .utf8))
            return mcpItems(root.value(at: location.keyPath)?.objectValue, location: location)
        case .skillsDirectory:
            return readSkills(location)
        case .markdownDirectory:
            return readMarkdownDirectory(location)
        case .file:
            return readSingleFile(location).map { [$0] } ?? []
        }
    }

    private static func mcpItems(_ servers: JSONObject?, location: SourceLocation) -> [ConfigItem] {
        guard let servers else { return [] }
        return servers.entries.compactMap { entry in
            guard case .object(let config) = entry.value else { return nil }
            let server = MCPServer(name: entry.key, config: config)
            return ConfigItem(
                id: "\(location.id)/\(entry.key)", name: entry.key, kind: .mcp, summary: server.summary,
                location: location, fileURL: location.url, isDirectory: false, isSymlink: false,
                resolvedURL: nil, content: .mcp(server)
            )
        }
    }

    private static func readSkills(_ location: SourceLocation) -> [ConfigItem] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: location.url, includingPropertiesForKeys: [.isSymbolicLinkKey], options: [.skipsHiddenFiles]
        ) else { return [] }

        return entries.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { entry in
            let resolved = entry.resolvingSymlinksInPath()
            let isSymlink = (try? entry.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? false
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: resolved.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                return nil
            }
            let skillFile = resolved.appending(path: "SKILL.md")
            guard let text = readText(skillFile) else { return nil }
            let frontmatter = Frontmatter.parse(text)
            return ConfigItem(
                id: "\(location.id)/\(entry.lastPathComponent)", name: entry.lastPathComponent, kind: .skill,
                summary: frontmatter.fields["description"] ?? frontmatter.body.markdownSummary,
                location: location, fileURL: entry, isDirectory: true, isSymlink: isSymlink,
                resolvedURL: isSymlink ? resolved : nil, content: .text(text)
            )
        }
    }

    private static func readMarkdownDirectory(_ location: SourceLocation) -> [ConfigItem] {
        let fm = FileManager.default
        let base = location.url.resolvingSymlinksInPath()
        guard let enumerator = fm.enumerator(
            at: base, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]
        ) else { return [] }

        var items: [ConfigItem] = []
        while let url = enumerator.nextObject() as? URL {
            let ext = url.pathExtension.lowercased()
            guard ext == "md" || ext == "mdc", let text = readText(url) else { continue }
            let relative = url.resolvingSymlinksInPath().path.hasPrefix(base.path + "/")
                ? String(url.resolvingSymlinksInPath().path.dropFirst(base.path.count + 1))
                : url.lastPathComponent
            let name = (relative as NSString).deletingPathExtension
            let frontmatter = Frontmatter.parse(text)
            items.append(ConfigItem(
                id: "\(location.id)/\(relative)", name: name, kind: location.kind,
                summary: frontmatter.fields["description"].flatMap { $0.isEmpty ? nil : $0 }
                    ?? frontmatter.body.markdownSummary,
                location: location, fileURL: url, isDirectory: false, isSymlink: false,
                resolvedURL: nil, content: .text(text)
            ))
        }
        return items.sorted { $0.name < $1.name }
    }

    private static func readSingleFile(_ location: SourceLocation) -> ConfigItem? {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: location.url.path, isDirectory: &isDirectory),
              !isDirectory.boolValue,
              let text = readText(location.url) else { return nil }
        let isSymlink = (try? location.url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? false
        return ConfigItem(
            id: location.id, name: location.url.lastPathComponent, kind: location.kind,
            summary: Frontmatter.parse(text).body.markdownSummary, location: location, fileURL: location.url,
            isDirectory: false, isSymlink: isSymlink,
            resolvedURL: isSymlink ? location.url.resolvingSymlinksInPath() : nil, content: .text(text)
        )
    }

    static func readText(_ url: URL) -> String? {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= maxTextSize else { return tr("(file too large to preview: {1} KB)", String(size / 1024)) }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}
