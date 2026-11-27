import Foundation

/// A memory of Claude Code's auto memory (a `.md` file in the project's memory folder).
public struct MemoryEntry: Identifiable, Hashable, Sendable {
    public var url: URL
    public var name: String
    public var summary: String?
    /// Type declared in the frontmatter (user, feedback, project, reference…).
    public var type: String?
    public var text: String
    public var modified: Date?
    public var id: String { url.path }
}

/// A project's memory folder: `~/.claude/projects/<slug>/memory`.
public struct MemoryFolder: Identifiable, Hashable, Sendable {
    public var url: URL
    public var slug: String
    /// Matching project, if it's one of the added ones.
    public var projectPath: String?
    /// Content of `MEMORY.md` (the index loaded in every session).
    public var index: String?
    public var entries: [MemoryEntry]
    public var id: String { url.path }

    public var lastModified: Date? { entries.compactMap(\.modified).max() }
}

public enum ClaudeMemory {
    public static let indexName = "MEMORY.md"

    /// Folder name Claude Code uses for a project: every non-alphanumeric character becomes `-`.
    public static func slug(for path: String) -> String {
        String(path.unicodeScalars.map { scalar in
            CharacterSet.alphanumerics.contains(scalar) && scalar.isASCII ? Character(scalar) : "-"
        })
    }

    public static func projectsDirectory(home: URL) -> URL {
        home.appending(path: ".claude/projects")
    }

    public static func folders(home: URL, projectPaths: [String]) -> [MemoryFolder] {
        let fm = FileManager.default
        let bySlug = Dictionary(projectPaths.map { (slug(for: $0), $0) }, uniquingKeysWith: { first, _ in first })
        let projectDirs = (try? fm.contentsOfDirectory(
            at: projectsDirectory(home: home), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        )) ?? []
        return projectDirs.compactMap { dir in
            let memory = dir.appending(path: "memory")
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: memory.path, isDirectory: &isDirectory), isDirectory.boolValue else { return nil }
            return folder(at: memory, slug: dir.lastPathComponent, projectPath: bySlug[dir.lastPathComponent])
        }
        .sorted { ($0.lastModified ?? .distantPast) > ($1.lastModified ?? .distantPast) }
    }

    static func folder(at url: URL, slug: String, projectPath: String?) -> MemoryFolder {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(
            at: url, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]
        )) ?? []
        var index: String?
        var entries: [MemoryEntry] = []
        for file in files where file.pathExtension.lowercased() == "md" {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            if file.lastPathComponent == indexName {
                index = text
                continue
            }
            let frontmatter = Frontmatter.parse(text)
            let type = frontmatter.fields["metadata.type"] ?? frontmatter.fields["type"]
            entries.append(MemoryEntry(
                url: file,
                name: frontmatter.fields["name"] ?? file.deletingPathExtension().lastPathComponent,
                summary: frontmatter.fields["description"] ?? frontmatter.body.markdownSummary,
                type: type,
                text: text,
                modified: try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            ))
        }
        return MemoryFolder(
            url: url, slug: slug, projectPath: projectPath, index: index,
            entries: entries.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        )
    }

    /// Saves the text of a memory (or of the index), with a backup.
    public static func save(_ text: String, to url: URL, session: inout BackupSession) throws {
        if FileManager.default.fileExists(atPath: url.path) {
            try session.backup(url)
        }
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Deletes a memory and its line in the `MEMORY.md` index.
    public static func delete(_ entry: MemoryEntry, session: inout BackupSession) throws {
        let fm = FileManager.default
        let indexURL = entry.url.deletingLastPathComponent().appending(path: indexName)
        try session.backup(entry.url)
        try fm.removeItem(at: entry.url)
        if let index = try? String(contentsOf: indexURL, encoding: .utf8) {
            let fileName = entry.url.lastPathComponent
            let lines = index.components(separatedBy: "\n")
            let kept = lines.filter { !$0.contains("(\(fileName))") }
            if kept.count != lines.count {
                try session.backup(indexURL)
                try kept.joined(separator: "\n").write(to: indexURL, atomically: true, encoding: .utf8)
            }
        }
    }

    /// Clears a project's memory (the folder is backed up and removed).
    public static func clear(_ folder: MemoryFolder, session: inout BackupSession) throws {
        guard FileManager.default.fileExists(atPath: folder.url.path) else { return }
        try session.backup(folder.url)
        try FileManager.default.removeItem(at: folder.url)
    }
}
