import Foundation

/// Persistent app state (projects and custom reads).
public struct AppState: Codable, Sendable, Equatable {
    public var projects: [Project] = []
    public var customRules: [ReadRule] = []
    /// Rule enable/disable overrides by id, relative to their default.
    public var ruleOverrides: [String: Bool] = [:]
    /// GitHub repositories the skill marketplace reads from.
    public var skillSources: [GitHubRef] = SkillCatalog.defaultSources
    /// Scopes (by `Scope.id`) where Claude Code also reads the shared `.agents/skills` folder,
    /// through links kept in sync by AgentDeck.
    public var claudeReadsAgents: [String: Bool] = [:]

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        projects = try container.decodeIfPresent([Project].self, forKey: .projects) ?? []
        customRules = try container.decodeIfPresent([ReadRule].self, forKey: .customRules) ?? []
        ruleOverrides = try container.decodeIfPresent([String: Bool].self, forKey: .ruleOverrides) ?? [:]
        skillSources = try container.decodeIfPresent([GitHubRef].self, forKey: .skillSources) ?? SkillCatalog.defaultSources
        claudeReadsAgents = try container.decodeIfPresent([String: Bool].self, forKey: .claudeReadsAgents) ?? [:]
    }
}

public struct StateStore: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public static func applicationSupportDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appending(path: "AgentDeck")
    }

    public func load() -> AppState {
        guard let data = try? Data(contentsOf: url) else { return AppState() }
        return (try? JSONDecoder.agentDeck.decode(AppState.self, from: data)) ?? AppState()
    }

    public func save(_ state: AppState) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder.agentDeck.encode(state)
        try data.write(to: url, options: .atomic)
    }
}

extension JSONEncoder {
    static var agentDeck: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension JSONDecoder {
    static var agentDeck: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

/// Projects the tools already know about, to suggest to the user.
public enum KnownProjects {
    public static func suggestions(home: URL, excluding existing: Set<String>) -> [String] {
        var paths: [String] = []
        let claudeJSON = home.appending(path: ".claude.json")
        if let data = try? Data(contentsOf: claudeJSON),
           let projects = (try? JSONValue.parse(data))?["projects"]?.objectValue {
            paths.append(contentsOf: projects.keys)
        }
        var seen = Set<String>()
        return paths.filter { path in
            guard !existing.contains(path), path != home.path, seen.insert(path).inserted else { return false }
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
        }
    }
}
