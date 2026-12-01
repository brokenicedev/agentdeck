import Foundation

/// The `skills` CLI (skills.sh, `npx skills …`).
///
/// It installs skills into the shared `.agents/skills` folder (`~/.agents/skills` with `-g`), which Cursor and
/// Codex read natively. For agents that don't read it, such as Claude Code, it links each skill into the agent's
/// own folder. Installed skills are recorded in a lock file (`~/.agents/.skill-lock.json` globally,
/// `skills-lock.json` in a project).
public enum SkillsCLI {
    public static let sharedFolder = ".agents/skills"

    /// The shared skills folder of a scope.
    public static func skillsFolder(for scope: Scope, home: URL) -> URL {
        root(of: scope, home: home).appending(path: sharedFolder).standardizedFileURL
    }

    /// Claude Code's skills folder in a scope (where the links go).
    public static func claudeFolder(for scope: Scope, home: URL) -> URL {
        root(of: scope, home: home).appending(path: ".claude/skills").standardizedFileURL
    }

    public static func lockURL(for scope: Scope, home: URL) -> URL {
        switch scope {
        case .global: home.appending(path: ".agents/.skill-lock.json")
        case .project(let path): URL(fileURLWithPath: path).appending(path: "skills-lock.json")
        }
    }

    private static func root(of scope: Scope, home: URL) -> URL {
        switch scope {
        case .global: home
        case .project(let path): URL(fileURLWithPath: path)
        }
    }

    // MARK: - Lock file

    /// A skill recorded in the lock file (the fields AgentDeck shows; the others are ignored).
    public struct LockEntry: Hashable, Sendable {
        public var name: String
        /// Short source, e.g. `vercel-labs/skills`.
        public var source: String?
        public var sourceType: String?
        public var sourceURL: String?
        public var commit: String?
        public var skillPath: String?
        public var installedAt: Date?
        public var updatedAt: Date?

        public init(name: String, source: String? = nil, sourceType: String? = nil, sourceURL: String? = nil,
                    commit: String? = nil, skillPath: String? = nil, installedAt: Date? = nil, updatedAt: Date? = nil) {
            self.name = name
            self.source = source
            self.sourceType = sourceType
            self.sourceURL = sourceURL
            self.commit = commit
            self.skillPath = skillPath
            self.installedAt = installedAt
            self.updatedAt = updatedAt
        }
    }

    /// Reads a lock file. Missing or unreadable files give an empty result.
    public static func readLock(_ url: URL) -> [String: LockEntry] {
        guard let data = try? Data(contentsOf: url),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let skills = root["skills"] as? [String: Any] else { return [:] }
        var result: [String: LockEntry] = [:]
        for (name, value) in skills {
            guard let fields = value as? [String: Any] else { continue }
            func string(_ key: String) -> String? {
                (fields[key] as? String).flatMap { $0.isEmpty ? nil : $0 }
            }
            result[name] = LockEntry(
                name: name, source: string("source"), sourceType: string("sourceType"),
                sourceURL: string("sourceUrl") ?? string("url"), commit: string("commit"),
                skillPath: string("skillPath"), installedAt: string("installedAt").flatMap(parseDate),
                updatedAt: string("updatedAt").flatMap(parseDate)
            )
        }
        return result
    }

    static func parseDate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }

    // MARK: - Installation

    /// How the CLI can be run on this Mac.
    public struct Installation: Hashable, Sendable {
        /// `skills` installed globally (e.g. `npm i -g skills`).
        public var executable: URL?
        /// `npx`, to run it without installing it.
        public var npx: URL?
        /// Version found (global install or npx cache).
        public var version: String?

        public init(executable: URL? = nil, npx: URL? = nil, version: String? = nil) {
            self.executable = executable
            self.npx = npx
            self.version = version
        }

        public var canRun: Bool { executable != nil || npx != nil }
    }

    /// Finds the CLI: a global install, or a copy in npx's cache (it has been run with `npx skills`).
    /// Returns nil if it has never been used on this Mac.
    public static func installation(home: URL) -> Installation? {
        let executable = AgentLauncher.findExecutable(names: ["skills"], home: home)
        let npx = AgentLauncher.findExecutable(names: ["npx"], home: home)
        let globalVersion = executable.flatMap { packageVersion(near: $0.resolvingSymlinksInPath()) }
        let cachedVersion = npxCacheVersion(home: home)
        guard executable != nil || cachedVersion != nil else { return nil }
        return Installation(executable: executable, npx: npx, version: globalVersion ?? cachedVersion)
    }

    /// Version of the `skills` package containing `file` (walking up to its package.json).
    static func packageVersion(near file: URL) -> String? {
        var directory = file.deletingLastPathComponent()
        for _ in 0..<6 {
            if let version = version(ofPackageAt: directory.appending(path: "package.json"), named: "skills") {
                return version
            }
            directory = directory.deletingLastPathComponent()
        }
        return nil
    }

    /// Newest `skills` version in npx's cache (`~/.npm/_npx/*/node_modules/skills`).
    static func npxCacheVersion(home: URL) -> String? {
        let cache = home.appending(path: ".npm/_npx")
        let folders = (try? FileManager.default.contentsOfDirectory(atPath: cache.path)) ?? []
        let versions = folders.compactMap { folder in
            version(ofPackageAt: cache.appending(path: "\(folder)/node_modules/skills/package.json"), named: "skills")
        }
        return versions.max { $0.compare($1, options: .numeric) == .orderedAscending }
    }

    private static func version(ofPackageAt url: URL, named name: String) -> String? {
        guard let data = try? Data(contentsOf: url),
              let package = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              package["name"] as? String == name else { return nil }
        return package["version"] as? String
    }

    // MARK: - Commands

    public enum Action: Hashable, Sendable {
        /// Install from a source (owner/repo, URL, local path). The CLI asks which skills and agents.
        case add(source: String)
        case list
        case check
        case update
        case remove(name: String)
    }

    /// The command line that runs `action` in `scope` (in the project folder, or with `-g` for global).
    public static func command(_ action: Action, scope: Scope, installation: Installation?) -> String {
        let quote = AgentLauncher.shellQuote
        var prefix = ""
        let program: String
        if let executable = installation?.executable {
            // Node scripts start with `#!/usr/bin/env node`: node sits next to the executable.
            prefix = "export PATH=\(quote(executable.deletingLastPathComponent().path)):$PATH && "
            program = quote(executable.path)
        } else if let npx = installation?.npx {
            prefix = "export PATH=\(quote(npx.deletingLastPathComponent().path)):$PATH && "
            program = "npx skills"
        } else {
            program = "npx skills"
        }
        if let path = scope.projectPath {
            prefix = "cd \(quote(path)) && " + prefix
        }
        let global = scope.isGlobal
        var parts: [String] = [program]
        switch action {
        case .add(let source):
            parts += ["add", quote(source)]
            if global { parts.append("-g") }
        case .list:
            parts.append("ls")
            if global { parts.append("-g") }
        case .check:
            parts.append("check")
        case .update:
            parts += ["update", global ? "-g" : "-p"]
        case .remove(let name):
            parts += ["remove", quote(name)]
            if global { parts.append("-g") }
        }
        return prefix + parts.joined(separator: " ")
    }

    // MARK: - Inventory

    /// Whether Claude Code sees a skill of the shared folder through a link in its own folder.
    public enum ClaudeLink: Hashable, Sendable {
        case linked
        case missing
        /// Claude's folder already has something else with that name (a real folder or a link elsewhere).
        case conflict
    }

    /// A skill in the shared `.agents/skills` folder.
    public struct Entry: Identifiable, Hashable, Sendable {
        public var name: String
        public var url: URL
        public var description: String?
        /// Recorded in the CLI's lock file; nil = added by hand or by another tool.
        public var lock: LockEntry?
        public var claudeLink: ClaudeLink
        public var id: String { url.path }
    }

    /// Skills of the shared folder of a scope, with their lock entry and Claude Code link.
    public static func inventory(scope: Scope, home: URL) -> [Entry] {
        let folder = skillsFolder(for: scope, home: home)
        let claude = claudeFolder(for: scope, home: home)
        let lock = readLock(lockURL(for: scope, home: home))
        return AgentsLinker.skillNames(in: folder).map { name in
            let url = folder.appending(path: name)
            let text = try? String(contentsOf: url.appending(path: "SKILL.md"), encoding: .utf8)
            let frontmatter = text.map(Frontmatter.parse)
            let description = frontmatter.flatMap { $0.fields["description"] ?? $0.body.markdownSummary }
            return Entry(
                name: name, url: url, description: description, lock: lock[name],
                claudeLink: AgentsLinker.linkState(name: name, source: folder, destination: claude)
            )
        }
    }

    /// Whether a scope has a shared skills folder or a lock file.
    public static func isUsed(in scope: Scope, home: URL) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: skillsFolder(for: scope, home: home).path)
            || fm.fileExists(atPath: lockURL(for: scope, home: home).path)
    }
}

/// Makes the skills of a shared folder visible to a tool that doesn't read it, with one symbolic link
/// per skill (what the `skills` CLI does for Claude Code). Links are relative, so they survive moving
/// the project and can be committed.
public enum AgentsLinker {
    public struct SyncResult: Equatable, Sendable {
        public var created: [String] = []
        public var removed: [String] = []
        public var conflicts: [String] = []
    }

    /// Skill folders (with a SKILL.md) in `folder`, sorted.
    public static func skillNames(in folder: URL) -> [String] {
        let fm = FileManager.default
        let entries = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
        return entries.filter { name in
            guard !name.hasPrefix(".") else { return false }
            var isDirectory: ObjCBool = false
            let url = folder.appending(path: name)
            return fm.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
                && fm.fileExists(atPath: url.appending(path: "SKILL.md").path)
        }
        .sorted()
    }

    /// Where the link at `url` points (made absolute), or nil if it isn't a symbolic link.
    static func linkTarget(_ url: URL) -> URL? {
        guard let raw = try? FileManager.default.destinationOfSymbolicLink(atPath: url.path) else { return nil }
        let target = raw.hasPrefix("/") ? URL(fileURLWithPath: raw) : url.deletingLastPathComponent().appending(path: raw)
        return target.standardizedFileURL
    }

    /// Whether `url` is a link pointing inside `source`.
    public static func pointsInto(_ url: URL, source: URL) -> Bool {
        guard let target = linkTarget(url) else { return false }
        let folders = Set([source.standardizedFileURL.path, source.resolvingSymlinksInPath().path])
        let targets = Set([target.path, target.resolvingSymlinksInPath().path])
        return targets.contains { path in folders.contains { path.hasPrefix($0 + "/") } }
    }

    public static func linkState(name: String, source: URL, destination: URL) -> SkillsCLI.ClaudeLink {
        let url = destination.appending(path: name)
        if pointsInto(url, source: source) { return .linked }
        let exists = FileManager.default.fileExists(atPath: url.path) || linkTarget(url) != nil
        return exists ? .conflict : .missing
    }

    /// Relative path from `directory` to `target` (e.g. `../../.agents/skills/x`).
    public static func relativePath(from directory: URL, to target: URL) -> String {
        let from = directory.standardizedFileURL.pathComponents
        let to = target.standardizedFileURL.pathComponents
        var common = 0
        while common < from.count, common < to.count, from[common] == to[common] { common += 1 }
        let ups = Array(repeating: "..", count: from.count - common)
        let parts = ups + to[common...]
        return parts.isEmpty ? "." : parts.joined(separator: "/")
    }

    /// Links every skill of `source` into `destination` and removes links into `source` whose skill
    /// no longer exists. Never touches real folders or links pointing elsewhere (reported as conflicts).
    @discardableResult
    public static func sync(source: URL, destination: URL) throws -> SyncResult {
        let fm = FileManager.default
        var result = SyncResult()
        let names = skillNames(in: source)
        if !names.isEmpty {
            try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        }
        for name in names {
            let link = destination.appending(path: name)
            switch linkState(name: name, source: source, destination: destination) {
            case .linked: continue
            case .conflict: result.conflicts.append(name)
            case .missing:
                let relative = relativePath(from: destination, to: source.appending(path: name))
                try fm.createSymbolicLink(atPath: link.path, withDestinationPath: relative)
                result.created.append(name)
            }
        }
        // Links left behind by skills removed from the shared folder.
        let existing = Set(names)
        for name in (try? fm.contentsOfDirectory(atPath: destination.path)) ?? [] where !existing.contains(name) {
            let link = destination.appending(path: name)
            guard pointsInto(link, source: source), !fm.fileExists(atPath: link.path) else { continue }
            try fm.removeItem(at: link)
            result.removed.append(name)
        }
        return result
    }

    /// Removes every link in `destination` pointing into `source`, saving each one in `session` first.
    /// The skills in `source` are not touched.
    @discardableResult
    public static func unlinkAll(source: URL, destination: URL, session: inout BackupSession) throws -> [String] {
        let fm = FileManager.default
        var removed: [String] = []
        for name in ((try? fm.contentsOfDirectory(atPath: destination.path)) ?? []).sorted() {
            let link = destination.appending(path: name)
            guard pointsInto(link, source: source) else { continue }
            if fm.fileExists(atPath: link.path) { try session.backup(link) }
            try fm.removeItem(at: link)
            removed.append(name)
        }
        return removed
    }
}
