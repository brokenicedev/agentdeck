import Foundation

/// Builds new items (or items coming from the marketplace) as "virtual" items written in Claude Code format,
/// so the copy engine can plan, convert and write them to any tool and scope, with previews and backups.
public enum Creator {
    /// Location of a virtual item: not on disk, owned by Claude Code (the format new items are written in).
    private static func virtualLocation(kind: ItemKind, format: SourceFormat, url: URL) -> SourceLocation {
        SourceLocation(
            url: url, keyPath: [], kind: kind, format: format, scope: .global, owner: .claudeCode,
            readers: [], origins: [:], readOnly: false, label: nil
        )
    }

    private static func temporaryFolder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "agentdeck-new-\(UUID().uuidString)")
    }

    /// Valid file/folder name from free text.
    public static func slug(_ text: String) -> String {
        let lowered = text.trimmingCharacters(in: .whitespaces).lowercased()
        let mapped = lowered.unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) && scalar.isASCII ? Character(scalar) : "-"
        }
        return String(mapped).split(separator: "-").joined(separator: "-")
    }

    // MARK: MCP

    public static func mcpItem(name: String, config: JSONObject) -> ConfigItem {
        let server = MCPServer(name: name, config: config)
        var location = virtualLocation(kind: .mcp, format: .mcpJSON, url: temporaryFolder().appending(path: "mcp.json"))
        location.keyPath = ["mcpServers"]
        return ConfigItem(
            id: "new://mcp/\(name)", name: name, kind: .mcp, summary: server.summary, location: location,
            fileURL: location.url, isDirectory: false, isSymlink: false, resolvedURL: nil, content: .mcp(server)
        )
    }

    /// Configuration from form fields. Arguments one per line (or space-separated), env/headers as `KEY=value` lines.
    public static func mcpConfig(remote: Bool, command: String, arguments: String, environment: String,
                                 url: String, headers: String) -> JSONObject {
        var config = JSONObject()
        func pairs(_ text: String, separators: [Character]) -> JSONObject {
            JSONObject(text.split(whereSeparator: \.isNewline).compactMap { line in
                let string = String(line)
                guard let index = string.firstIndex(where: separators.contains) else { return nil }
                let key = string[..<index].trimmingCharacters(in: .whitespaces)
                let value = string[string.index(after: index)...].trimmingCharacters(in: .whitespaces)
                return key.isEmpty ? nil : .init(key: key, value: .string(value))
            })
        }
        if remote {
            let trimmed = url.trimmingCharacters(in: .whitespaces)
            config["type"] = .string(trimmed.hasSuffix("/sse") ? "sse" : "http")
            config["url"] = .string(trimmed)
            let headerObject = pairs(headers, separators: [":", "="])
            if !headerObject.isEmpty { config["headers"] = .object(headerObject) }
        } else {
            config["command"] = .string(command.trimmingCharacters(in: .whitespaces))
            let lines = arguments.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            let args = lines.count == 1 ? lines[0].split(separator: " ").map(String.init) : lines.filter { !$0.isEmpty }
            if !args.isEmpty { config["args"] = .array(args.map(JSONValue.string)) }
            let env = pairs(environment, separators: ["="])
            if !env.isEmpty { config["env"] = .object(env) }
        }
        return config
    }

    // MARK: Text items (rules, agents, commands, instructions)

    public static func textItem(kind: ItemKind, name: String, text: String) -> ConfigItem {
        let fileName = kind == .instruction ? name : "\(name).md"
        let url = temporaryFolder().appending(path: fileName)
        let location = virtualLocation(kind: kind, format: kind == .instruction ? .file : .markdownDirectory, url: url)
        return ConfigItem(
            id: "new://\(kind.rawValue)/\(name)", name: name, kind: kind,
            summary: Frontmatter.parse(text).fields["description"], location: location, fileURL: url,
            isDirectory: false, isSymlink: false, resolvedURL: nil, content: .text(text)
        )
    }

    /// Rule in Claude Code format: `paths` limits it to some files, otherwise it's always loaded.
    public static func ruleText(paths: [String], body: String) -> String {
        guard !paths.isEmpty else { return body }
        return (["---", "paths:"] + paths.map { "  - " + Frontmatter.quote($0) } + ["---", ""]).joined(separator: "\n") + body
    }

    /// Agent or command with name/description frontmatter.
    public static func markdownWithFrontmatter(name: String, description: String, body: String) -> String {
        var lines = ["---", "name: \(name)"]
        if !description.isEmpty { lines.append("description: " + Frontmatter.quote(description)) }
        lines += ["---", ""]
        return lines.joined(separator: "\n") + body
    }

    // MARK: Skills

    /// Writes a new skill folder (with SKILL.md) in a temporary location.
    public static func makeSkillFolder(name: String, description: String, body: String) throws -> URL {
        let folder = temporaryFolder().appending(path: name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let text = markdownWithFrontmatter(name: name, description: description, body: body)
        try text.write(to: folder.appending(path: "SKILL.md"), atomically: true, encoding: .utf8)
        return folder
    }

    /// Skill item from a folder that contains SKILL.md (written here, chosen by the user or downloaded).
    public static func skillItem(folder: URL) -> ConfigItem? {
        let skillFile = folder.appending(path: "SKILL.md")
        guard let text = try? String(contentsOf: skillFile, encoding: .utf8) else { return nil }
        let frontmatter = Frontmatter.parse(text)
        let location = virtualLocation(kind: .skill, format: .skillsDirectory, url: folder.deletingLastPathComponent())
        return ConfigItem(
            id: "new://skill/\(folder.path)", name: folder.lastPathComponent, kind: .skill,
            summary: frontmatter.fields["description"], location: location, fileURL: folder,
            isDirectory: true, isSymlink: false, resolvedURL: nil, content: .text(text)
        )
    }
}
