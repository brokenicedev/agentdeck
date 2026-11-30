import Foundation

/// Files saved in a backup session, so they can be restored.
public struct BackupManifest: Codable, Sendable, Hashable {
    public struct Entry: Codable, Sendable, Hashable {
        /// Original absolute path.
        public var original: String
        /// Path of the copy, relative to the session folder.
        public var relative: String
    }

    public var label: String
    public var date: Date
    public var entries: [Entry]
}

/// A backup session: several files saved in the same folder, with a manifest.
public struct BackupSession: Sendable {
    public let folder: URL
    public private(set) var manifest: BackupManifest

    init(folder: URL, label: String) {
        self.folder = folder
        self.manifest = BackupManifest(label: label, date: Date(), entries: [])
    }

    public var isEmpty: Bool { manifest.entries.isEmpty }

    /// Saves a copy of `url` (file or folder). Each path is saved only once per session.
    @discardableResult
    public mutating func backup(_ url: URL) throws -> URL {
        let relative = String(url.path.drop(while: { $0 == "/" }))
        let destination = folder.appending(path: relative)
        if manifest.entries.contains(where: { $0.original == url.path }) { return destination }
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: url, to: destination)
        manifest.entries.append(.init(original: url.path, relative: relative))
        try writeManifest()
        return destination
    }

    func writeManifest() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(manifest).write(to: folder.appending(path: "manifest.json"), options: .atomic)
    }
}

/// A session saved on disk.
public struct BackupRecord: Identifiable, Sendable, Hashable {
    public var folder: URL
    public var manifest: BackupManifest?
    public var id: String { folder.path }

    public var label: String { manifest?.label ?? tr("Backup") }
    public var date: Date {
        manifest?.date
            ?? ((try? folder.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast)
    }
    public var isRestorable: Bool { !(manifest?.entries.isEmpty ?? true) }
}

/// Safety copies in `~/Library/Application Support/AgentDeck/Backups`.
public struct BackupService: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public func startSession(label: String) -> BackupSession {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let name = "\(formatter.string(from: Date()))_\(UUID().uuidString.prefix(4))"
        return BackupSession(folder: root.appending(path: name), label: label)
    }

    /// Backs up a single file in its own session.
    public func backup(_ url: URL, label: String = tr("Change")) throws -> URL {
        var session = startSession(label: label)
        return try session.backup(url)
    }

    public func records() -> [BackupRecord] {
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles]
        )) ?? []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return folders.map { folder in
            let manifest = (try? Data(contentsOf: folder.appending(path: "manifest.json")))
                .flatMap { try? decoder.decode(BackupManifest.self, from: $0) }
            return BackupRecord(folder: folder, manifest: manifest)
        }
        .sorted { $0.date > $1.date }
    }

    /// Puts the session's files back. The current state is first saved in a new session.
    @discardableResult
    public func restore(_ record: BackupRecord) throws -> BackupSession {
        guard let manifest = record.manifest else { return startSession(label: tr("Restore")) }
        let fm = FileManager.default
        var safety = startSession(label: tr("Before restoring “{1}”", manifest.label))
        for entry in manifest.entries {
            let original = URL(fileURLWithPath: entry.original)
            let copy = record.folder.appending(path: entry.relative)
            // A saved relative symlink may not resolve inside the backup folder: it's still restorable.
            let isLink = (try? fm.destinationOfSymbolicLink(atPath: copy.path)) != nil
            guard fm.fileExists(atPath: copy.path) || isLink else { continue }
            if fm.fileExists(atPath: original.path) || (try? fm.destinationOfSymbolicLink(atPath: original.path)) != nil {
                try safety.backup(original)
                try fm.removeItem(at: original)
            }
            try fm.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: copy, to: original)
        }
        return safety
    }

    public func delete(_ record: BackupRecord) throws {
        try FileManager.default.removeItem(at: record.folder)
    }
}
