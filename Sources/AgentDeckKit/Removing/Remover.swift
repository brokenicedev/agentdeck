import Foundation

/// An item that will be removed, with the other tools that see it (and will lose it).
public struct RemovalPlan: Identifiable, Hashable, Sendable {
    public var item: ConfigItem
    public var alsoAffects: [ToolID]
    public var id: String { item.id }
}

/// Result of planning a factory reset.
public struct ResetPlan: Sendable {
    /// The tool's items that will be removed.
    public var removals: [RemovalPlan]
    /// Items the tool sees but that belong to other tools (compatibility reads):
    /// they are not touched.
    public var kept: [ConfigItem]
}

public enum Remover {
    /// What to remove to bring `tool` back to factory settings in the given scopes.
    /// Only what the tool reads natively is removed; built-in items are never touched.
    public static func resetPlan(tool: ToolID, results: [ScanResult], kinds: Set<ItemKind>) -> ResetPlan {
        var removals: [RemovalPlan] = []
        var kept: [ConfigItem] = []
        for result in results {
            for item in result.items where kinds.contains(item.kind) && item.readers.contains(tool) {
                if item.location.readOnly { continue }
                if (item.location.origins[tool] ?? .native) == .native {
                    removals.append(RemovalPlan(item: item, alsoAffects: item.readers.filter { $0 != tool }))
                } else {
                    kept.append(item)
                }
            }
        }
        return ResetPlan(removals: removals, kept: kept)
    }

    /// Removes the items, first saving every touched file in the backup session.
    /// MCP servers are removed from their configuration file, leaving the rest untouched.
    @discardableResult
    public static func remove(_ items: [ConfigItem], session: inout BackupSession) throws -> Int {
        let fm = FileManager.default
        var removed = 0

        // MCP: a single write per file.
        let servers = items.filter { $0.kind == .mcp }
        for (path, group) in Dictionary(grouping: servers, by: { $0.location.url.resolvingSymlinksInPath().path }) {
            let url = URL(fileURLWithPath: path)
            guard fm.fileExists(atPath: path), let first = group.first else { continue }
            try session.backup(url)
            if first.location.format == .mcpTOML {
                var text = try String(contentsOf: url, encoding: .utf8)
                for item in group {
                    text = TOMLWriter.removingTables(withPrefix: first.location.keyPath + [item.name], from: text)
                }
                try text.write(to: url, atomically: true, encoding: .utf8)
            } else {
                let data = try Data(contentsOf: url)
                guard var root = try JSONValue.parse(data).objectValue else { throw CopyError.notAnObject(url) }
                for item in group where root.value(at: item.location.keyPath + [item.name]) != nil {
                    root.setValue(nil, at: item.location.keyPath + [item.name])
                }
                let output = JSONValue.object(root).serialized() + (data.last == 0x0A ? "\n" : "")
                try output.write(to: url, atomically: true, encoding: .utf8)
            }
            removed += group.count
        }

        // Files and folders (skills, rules, agents, commands, instructions).
        for item in items where item.kind != .mcp {
            let url = item.fileURL
            let isLink = (try? fm.destinationOfSymbolicLink(atPath: url.path)) != nil
            guard isLink || fm.fileExists(atPath: url.path) else { continue }
            try session.backup(url)
            // For a link, only the link is removed, not the folder it points to.
            try fm.removeItem(at: url)
            removed += 1
        }
        return removed
    }
}
