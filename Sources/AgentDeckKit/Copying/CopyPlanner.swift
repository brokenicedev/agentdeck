import Foundation

public struct CopyTarget: Hashable, Sendable {
    public var scope: Scope
    public var tool: ToolID

    public init(scope: Scope, tool: ToolID) {
        self.scope = scope
        self.tool = tool
    }
}

public enum CopyStatus: Hashable, Sendable {
    /// The destination doesn't exist: it will be created.
    case new
    /// The destination exists and is already identical.
    case identical
    /// The destination exists and is different.
    case conflict
    /// The copy isn't possible.
    case blocked(String)

    public var isActionable: Bool {
        switch self {
        case .new, .conflict: true
        case .identical, .blocked: false
        }
    }
}

public enum ConflictResolution: String, CaseIterable, Sendable {
    case overwrite
    case skip
    /// Instruction files only: appends the content at the end.
    case append
}

public enum CopyPayload: Hashable, Sendable {
    case mcpJSON(name: String, keyPath: [String], config: JSONObject)
    case mcpTOML(name: String, config: JSONObject)
    case directory(source: URL)
    case text(String)
}

/// What will happen when copying an item to a destination. Shown to the user before writing.
public struct CopyPlan: Identifiable, Hashable, Sendable {
    public var item: ConfigItem
    public var target: CopyTarget
    public var destination: SourceLocation?
    public var destinationURL: URL?
    public var status: CopyStatus
    public var notes: [String] = []
    public var warnings: [String] = []
    public var payload: CopyPayload?
    public var supportsAppend = false
    /// Modification date read while planning: if it changes before writing, we stop.
    public var expectedModificationDate: Date?

    public var id: String {
        "\(item.id)→\(target.tool.rawValue)@\(target.scope.id)"
    }
}

public enum CopyError: Error, CustomStringConvertible {
    case changedOnDisk(URL)
    case notAnObject(URL)

    public var description: String {
        switch self {
        case .changedOnDisk(let url): tr("{1} changed in the meantime: refresh and try again.", url.lastPathComponent)
        case .notAnObject(let url): tr("{1} doesn't contain a JSON object.", url.lastPathComponent)
        }
    }
}

public enum ApplyOutcome: Sendable {
    case written(backup: URL?)
    case skipped
}

public enum CopyPlanner {
    // MARK: - Planning

    public static func plan(item: ConfigItem, target: CopyTarget, rules: [ReadRule], home: URL) -> CopyPlan {
        var plan = CopyPlan(item: item, target: target, status: .blocked(""))
        guard let rule = Catalog.writeRule(kind: item.kind, tool: target.tool, scope: target.scope.ruleScope, rules: rules),
              let destination = rule.resolve(scope: target.scope, home: home) else {
            plan.status = .blocked(target.scope.isGlobal
                ? tr("{1} has no location for global {2}.", target.tool.displayName, item.kind.lowercasedPlural)
                : tr("{1} has no location for project {2}.", target.tool.displayName, item.kind.lowercasedPlural))
            return plan
        }
        plan.destination = destination

        switch item.content {
        case .mcp(let server):
            planMCP(&plan, server: server, destination: destination, home: home)
        case .text(let text):
            planFile(&plan, text: text, destination: destination)
        }
        return plan
    }

    private static func planMCP(_ plan: inout CopyPlan, server: MCPServer, destination: SourceLocation, home: URL) {
        let item = plan.item
        let source: ToolID = item.location.format == .mcpTOML ? .codex : item.location.owner
        let conversion = MCPConverter.convert(server.config, from: source, to: plan.target.tool)
        plan.notes += conversion.notes
        plan.destinationURL = destination.url
        if let blocked = conversion.blocked {
            plan.status = .blocked(blocked)
            return
        }
        if destination.id == item.location.id {
            plan.status = .blocked(tr("It's already in this location."))
            return
        }

        let fm = FileManager.default
        var existing: JSONObject?
        if fm.fileExists(atPath: destination.url.path) {
            plan.expectedModificationDate = modificationDate(destination.url)
            do {
                if destination.format == .mcpTOML {
                    let root = try MiniTOML.parse(String(contentsOf: destination.url, encoding: .utf8))
                    existing = root.value(at: destination.keyPath + [server.name])?.objectValue
                } else {
                    let root = try JSONValue.parse(Data(contentsOf: destination.url))
                    guard root.objectValue != nil else { throw CopyError.notAnObject(destination.url) }
                    existing = root.value(at: destination.keyPath + [server.name])?.objectValue
                }
            } catch {
                plan.status = .blocked(tr("The destination file can't be read: {1}", "\(error)"))
                return
            }
        }

        plan.payload = destination.format == .mcpTOML
            ? .mcpTOML(name: server.name, config: conversion.config)
            : .mcpJSON(name: server.name, keyPath: destination.keyPath, config: conversion.config)
        if let existing {
            plan.status = existing.isEquivalent(to: conversion.config) ? .identical : .conflict
        } else {
            plan.status = .new
        }

        if server.secretCount > 0 {
            plan.warnings.append(tr("Contains {1} values in env/headers (possibly tokens): they will be copied as they are.", String(server.secretCount)))
        }
        if destination.url.path == home.appending(path: ".claude.json").path {
            plan.warnings.append(tr("Claude Code rewrites ~/.claude.json often: close open sessions before copying."))
        }
    }

    private static func planFile(_ plan: inout CopyPlan, text: String, destination: SourceLocation) {
        let item = plan.item
        let target = plan.target.tool
        let fm = FileManager.default

        switch item.kind {
        case .skill:
            let destinationURL = destination.url.appending(path: item.fileURL.lastPathComponent)
            let source = item.resolvedURL ?? item.fileURL
            plan.destinationURL = destinationURL
            if samePath(source, destinationURL) || samePath(item.fileURL, destinationURL) {
                plan.status = .blocked(tr("It's already in this location."))
                return
            }
            plan.payload = .directory(source: source)
            if item.isSymlink {
                plan.notes.append(tr("It's a symbolic link: the actual content will be copied."))
            }
            if fm.fileExists(atPath: destinationURL.path) {
                plan.status = fm.contentsEqual(atPath: source.path, andPath: destinationURL.path) ? .identical : .conflict
            } else {
                plan.status = .new
            }
            return

        case .instruction:
            let destinationURL = destination.format == .file
                ? destination.url
                : destination.url.appending(path: item.fileURL.lastPathComponent)
            plan.supportsAppend = true
            plan.payload = .text(text)
            if item.fileURL.lastPathComponent != destinationURL.lastPathComponent {
                plan.notes.append(tr("The content of {1} will be written to {2}.", item.fileURL.lastPathComponent, destinationURL.lastPathComponent))
            }
            finishTextPlan(&plan, text: text, destinationURL: destinationURL)

        case .rule, .agent, .command:
            var output = text
            var ext = item.fileURL.pathExtension.isEmpty ? "md" : item.fileURL.pathExtension
            var name = item.location.format == .file ? "project-rules" : item.name
            if item.kind == .rule {
                ext = target == .cursor ? "mdc" : "md"
                let conversion = RuleConverter.convert(text, from: item.location.owner, to: target)
                output = conversion.text
                plan.notes += conversion.notes
                if item.location.format == .file { name = "cursorrules" }
            } else if item.location.owner != target {
                plan.notes.append(tr("Frontmatter fields specific to {1} may not be used by {2}.", item.location.owner.displayName, target.displayName))
            }
            let destinationURL = destination.format == .file
                ? destination.url
                : destination.url.appending(path: "\(name).\(ext)")
            plan.payload = .text(output)
            finishTextPlan(&plan, text: output, destinationURL: destinationURL)

        case .mcp:
            plan.status = .blocked(tr("Unsupported format."))
        }
    }

    private static func finishTextPlan(_ plan: inout CopyPlan, text: String, destinationURL: URL) {
        plan.destinationURL = destinationURL
        if samePath(plan.item.fileURL, destinationURL) {
            plan.status = .blocked(tr("It's already in this location."))
            return
        }
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            plan.expectedModificationDate = modificationDate(destinationURL)
            let existing = try? String(contentsOf: destinationURL, encoding: .utf8)
            plan.status = existing == text ? .identical : .conflict
        } else {
            plan.status = .new
        }
    }

    // MARK: - Writing

    @discardableResult
    public static func apply(_ plan: CopyPlan, resolution: ConflictResolution, backups: BackupService) throws -> ApplyOutcome {
        guard let destinationURL = plan.destinationURL, let payload = plan.payload else { return .skipped }
        switch plan.status {
        case .blocked, .identical: return .skipped
        case .conflict where resolution == .skip: return .skipped
        default: break
        }

        let fm = FileManager.default
        // Files are written to the real file, so a symbolic link stays intact.
        let fileURL = destinationURL.resolvingSymlinksInPath()
        if let expected = plan.expectedModificationDate, modificationDate(fileURL) != expected {
            throw CopyError.changedOnDisk(fileURL)
        }

        var backup: URL?
        switch payload {
        case .mcpJSON(let name, let keyPath, let config):
            var root = JSONObject()
            var trailingNewline = true
            if fm.fileExists(atPath: fileURL.path) {
                backup = try backups.backup(fileURL)
                let data = try Data(contentsOf: fileURL)
                guard let object = try JSONValue.parse(data).objectValue else { throw CopyError.notAnObject(fileURL) }
                root = object
                trailingNewline = data.last == 0x0A
            }
            root.setValue(.object(config), at: keyPath + [name])
            try write(JSONValue.object(root).serialized() + (trailingNewline ? "\n" : ""), to: fileURL)

        case .mcpTOML(let name, let config):
            var text = ""
            if fm.fileExists(atPath: fileURL.path) {
                backup = try backups.backup(fileURL)
                text = try String(contentsOf: fileURL, encoding: .utf8)
            }
            if plan.status == .conflict {
                text = TOMLWriter.removingTables(withPrefix: ["mcp_servers", name], from: text)
            }
            if !text.isEmpty {
                if !text.hasSuffix("\n") { text += "\n" }
                if !text.hasSuffix("\n\n") { text += "\n" }
            }
            text += TOMLWriter.mcpServerTable(name: name, config: config)
            try write(text, to: fileURL)

        case .directory(let source):
            if fm.fileExists(atPath: destinationURL.path) {
                backup = try backups.backup(destinationURL)
                try fm.removeItem(at: destinationURL)
            }
            try fm.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: source, to: destinationURL)

        case .text(let text):
            var output = text
            if fm.fileExists(atPath: fileURL.path) {
                backup = try backups.backup(fileURL)
                if plan.status == .conflict, resolution == .append,
                   let existing = try? String(contentsOf: fileURL, encoding: .utf8) {
                    output = existing + (existing.hasSuffix("\n") ? "\n" : "\n\n") + text
                }
            }
            try write(output, to: fileURL)
        }
        return .written(backup: backup)
    }

    private static func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private static func samePath(_ a: URL, _ b: URL) -> Bool {
        a.resolvingSymlinksInPath().standardizedFileURL.path == b.resolvingSymlinksInPath().standardizedFileURL.path
    }

    static func modificationDate(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }
}
