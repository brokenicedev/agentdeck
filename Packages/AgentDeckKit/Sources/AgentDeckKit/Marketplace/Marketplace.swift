import Foundation

// MARK: - Skills from GitHub

/// A skill found in a GitHub source.
public struct MarketplaceSkill: Codable, Hashable, Identifiable, Sendable {
    public var source: GitHubRef
    public var branch: String
    /// Folder of the skill inside the repository (the one containing SKILL.md).
    public var path: String
    public var name: String
    public var summary: String?
    /// Every file of the skill folder, relative to the repository root.
    public var files: [String]

    public var id: String { "\(source.owner)/\(source.repo)/\(path)" }
    public var webURL: URL? { URL(string: "https://github.com/\(source.owner)/\(source.repo)/tree/\(branch)/\(path)") }
}

/// Cached index of one source.
struct SkillIndex: Codable {
    var source: GitHubRef
    var treeSignature: String
    var skills: [MarketplaceSkill]
}

public enum SkillCatalog {
    /// Official sources offered by default.
    public static let defaultSources = [GitHubRef(owner: "anthropics", repo: "skills")]

    /// Finds skills in a source: one API request for the tree, then each SKILL.md from raw URLs.
    /// The index is cached and rebuilt only when the tree changes.
    public static func skills(in source: GitHubRef, client: GitHubClient, cacheDirectory: URL) async throws -> [MarketplaceSkill] {
        let branch = try await client.defaultBranch(source)
        let tree = try await client.tree(source, branch: branch)
        let prefix = source.path.map { $0.hasSuffix("/") ? $0 : $0 + "/" } ?? ""
        let skillFiles = tree.filter { $0.isFile && ($0.path.hasSuffix("/SKILL.md") || $0.path == "SKILL.md") && $0.path.hasPrefix(prefix) }
        let signature = String(tree.count) + ":" + skillFiles.map(\.path).joined(separator: ",").hashValueString

        let indexURL = cacheDirectory.appending(path: "skills-\(source.owner)-\(source.repo)-\((source.path ?? "").replacingOccurrences(of: "/", with: "_")).json")
        if let data = try? Data(contentsOf: indexURL),
           let index = try? JSONDecoder().decode(SkillIndex.self, from: data),
           index.treeSignature == signature {
            return index.skills
        }

        var skills: [MarketplaceSkill] = []
        for file in skillFiles {
            let folder = (file.path as NSString).deletingLastPathComponent
            let files = tree.filter { $0.isFile && (folder.isEmpty || $0.path.hasPrefix(folder + "/")) }.map(\.path)
            var name = folder.isEmpty ? source.repo : (folder as NSString).lastPathComponent
            var summary: String?
            if let data = try? await client.raw(source, branch: branch, path: file.path),
               let text = String(data: data, encoding: .utf8) {
                let frontmatter = Frontmatter.parse(text)
                name = frontmatter.fields["name"].flatMap { $0.isEmpty ? nil : $0 } ?? name
                summary = frontmatter.fields["description"] ?? frontmatter.body.markdownSummary
            }
            skills.append(MarketplaceSkill(source: source, branch: branch, path: folder, name: name, summary: summary, files: files))
        }
        skills.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(SkillIndex(source: source, treeSignature: signature, skills: skills)) {
            try? data.write(to: indexURL, options: .atomic)
        }
        return skills
    }

    /// Text of a skill's SKILL.md (for previews).
    public static func skillText(_ skill: MarketplaceSkill, client: GitHubClient) async throws -> String {
        let path = skill.path.isEmpty ? "SKILL.md" : skill.path + "/SKILL.md"
        let data = try await client.raw(skill.source, branch: skill.branch, path: path)
        return String(decoding: data, as: UTF8.self)
    }

    /// Downloads every file of the skill into a temporary folder named after the skill, ready to be installed.
    public static func download(_ skill: MarketplaceSkill, client: GitHubClient) async throws -> URL {
        let folderName = skill.path.isEmpty ? skill.source.repo : (skill.path as NSString).lastPathComponent
        let root = FileManager.default.temporaryDirectory.appending(path: "agentdeck-install-\(UUID().uuidString)")
        let destination = root.appending(path: folderName)
        // Many files: one archive of the repository instead of a request per file.
        if skill.files.count > archiveThreshold {
            return try await downloadArchive(skill, to: destination)
        }
        for file in skill.files {
            let relative = skill.path.isEmpty ? file : String(file.dropFirst(skill.path.count + 1))
            let data = try await client.raw(skill.source, branch: skill.branch, path: file)
            let target = destination.appending(path: relative)
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: target)
        }
        return destination
    }

    static let archiveThreshold = 40

    /// Downloads the repository's tar.gz (codeload, not counted against the API limit) and keeps only the skill folder.
    static func downloadArchive(_ skill: MarketplaceSkill, to destination: URL) async throws -> URL {
        let fm = FileManager.default
        let archiveURL = "https://codeload.github.com/\(skill.source.owner)/\(skill.source.repo)/tar.gz/\(skill.branch)"
        guard let url = URL(string: archiveURL) else { throw GitHubError(status: 0, url: archiveURL) }
        var request = URLRequest(url: url)
        request.setValue("AgentDeck", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 120
        let (file, response) = try await URLSession.shared.download(for: request)
        defer { try? fm.removeItem(at: file) }
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw GitHubError(status: http.statusCode, url: archiveURL)
        }

        let extracted = destination.deletingLastPathComponent().appending(path: ".archive")
        try fm.createDirectory(at: extracted, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: extracted) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-xzf", file.path, "-C", extracted.path]
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0,
              let top = try fm.contentsOfDirectory(at: extracted, includingPropertiesForKeys: nil).first else {
            throw GitHubError(status: 0, url: archiveURL)
        }
        let source = skill.path.isEmpty ? top : top.appending(path: skill.path)
        guard fm.fileExists(atPath: source.appending(path: "SKILL.md").path) else {
            throw GitHubError(status: 404, url: tr("SKILL.md not found in {1}", skill.source.displayName))
        }
        try fm.moveItem(at: source, to: destination)
        return destination
    }

    /// Downloads a skill from a GitHub folder URL (e.g. `https://github.com/owner/repo/tree/main/skills/pdf`).
    public static func download(from ref: GitHubRef, client: GitHubClient) async throws -> URL {
        let branch = try await client.defaultBranch(ref)
        let tree = try await client.tree(ref, branch: branch)
        let folder = ref.path ?? ""
        let files = tree.filter { $0.isFile && (folder.isEmpty || $0.path.hasPrefix(folder + "/")) }.map(\.path)
        guard files.contains(where: { $0 == (folder.isEmpty ? "SKILL.md" : folder + "/SKILL.md") }) else {
            throw GitHubError(status: 404, url: tr("SKILL.md not found in {1}", ref.displayName))
        }
        let skill = MarketplaceSkill(source: GitHubRef(owner: ref.owner, repo: ref.repo), branch: branch, path: folder,
                                     name: (folder as NSString).lastPathComponent, summary: nil, files: files)
        return try await download(skill, client: client)
    }
}

private extension String {
    /// Stable short hash (Swift's hashValue changes between launches).
    var hashValueString: String {
        var hash: UInt64 = 5381
        for byte in utf8 { hash = (hash &* 33) ^ UInt64(byte) }
        return String(hash, radix: 36)
    }
}

// MARK: - MCP registry

/// A server from the official MCP registry (registry.modelcontextprotocol.io).
public struct RegistryServer: Hashable, Identifiable, Sendable {
    public struct Variable: Hashable, Sendable {
        public var name: String
        public var summary: String?
        public var isRequired: Bool
        public var isSecret: Bool
        public var defaultValue: String?
    }

    public struct Package: Hashable, Sendable {
        public var registryType: String
        public var identifier: String
        public var version: String?
        public var runtimeHint: String?
        public var runtimeArguments: [String]
        public var packageArguments: [String]
        public var environment: [Variable]
    }

    public struct Remote: Hashable, Sendable {
        public var type: String
        public var url: String
        public var headers: [Variable]
    }

    public var name: String
    public var title: String?
    public var summary: String?
    public var version: String?
    public var repositoryURL: String?
    public var websiteURL: String?
    public var packages: [Package]
    public var remotes: [Remote]

    public var id: String { name }
    public var displayName: String { title ?? name.split(separator: "/").last.map(String.init) ?? name }

    /// Short name used as the key in configuration files.
    public var configName: String {
        let base = name.split(separator: "/").last.map(String.init) ?? name
        return base.replacingOccurrences(of: "-mcp", with: "").replacingOccurrences(of: "mcp-", with: "")
    }

    init?(json: JSONValue) {
        guard let server = json["server"], let name = server["name"]?.stringValue else { return nil }
        self.name = name
        title = server["title"]?.stringValue
            ?? server["_meta"]?["io.modelcontextprotocol.registry/publisher-provided"]?["title"]?.stringValue
        summary = server["description"]?.stringValue
        version = server["version"]?.stringValue
        repositoryURL = server["repository"]?["url"]?.stringValue
        websiteURL = server["websiteUrl"]?.stringValue

        func variables(_ value: JSONValue?) -> [Variable] {
            (value?.arrayValue ?? []).compactMap { item in
                guard let name = item["name"]?.stringValue else { return nil }
                return Variable(
                    name: name, summary: item["description"]?.stringValue,
                    isRequired: item["isRequired"] == .bool(true), isSecret: item["isSecret"] == .bool(true),
                    defaultValue: item["default"]?.stringValue ?? item["value"]?.stringValue
                )
            }
        }
        func arguments(_ value: JSONValue?) -> [String] {
            (value?.arrayValue ?? []).flatMap { argument -> [String] in
                let value = argument["value"]?.stringValue ?? argument["default"]?.stringValue
                if argument["type"]?.stringValue == "named", let name = argument["name"]?.stringValue {
                    return [name] + (value.map { [$0] } ?? [])
                }
                return value.map { [$0] } ?? []
            }
        }
        packages = (server["packages"]?.arrayValue ?? []).compactMap { package in
            guard let identifier = package["identifier"]?.stringValue else { return nil }
            return Package(
                registryType: package["registryType"]?.stringValue ?? "npm", identifier: identifier,
                version: package["version"]?.stringValue, runtimeHint: package["runtimeHint"]?.stringValue,
                runtimeArguments: arguments(package["runtimeArguments"]),
                packageArguments: arguments(package["packageArguments"]),
                environment: variables(package["environmentVariables"])
            )
        }
        remotes = (server["remotes"]?.arrayValue ?? []).compactMap { remote in
            guard let url = remote["url"]?.stringValue else { return nil }
            return Remote(type: remote["type"]?.stringValue ?? "streamable-http", url: url, headers: variables(remote["headers"]))
        }
    }

    /// Configuration in Claude Code format, ready for the "New" sheet (and converted for other tools).
    /// Secrets and required values become `${NAME}` references to fill in.
    public func configuration(preferRemote: Bool = false) -> JSONObject {
        var config = JSONObject()
        if let remote = remotes.first, preferRemote || packages.isEmpty {
            config["type"] = .string(remote.type == "sse" ? "sse" : "http")
            config["url"] = .string(remote.url)
            if !remote.headers.isEmpty {
                config["headers"] = .object(JSONObject(remote.headers.map { header in
                    let variable = header.name.uppercased().replacingOccurrences(of: "-", with: "_")
                    let value = header.name.lowercased() == "authorization" ? "Bearer ${\(variable)}" : "${\(variable)}"
                    return .init(key: header.name, value: .string(header.defaultValue ?? value))
                }))
            }
            return config
        }
        guard let package = packages.first else { return config }
        let versioned = package.version.map { "\(package.identifier)@\($0)" } ?? package.identifier
        switch package.registryType {
        case "pypi":
            config["command"] = .string(package.runtimeHint ?? "uvx")
            config["args"] = .array((package.runtimeArguments + [package.identifier] + package.packageArguments).map(JSONValue.string))
        case "oci", "docker":
            let image = package.version.map { "\(package.identifier):\($0)" } ?? package.identifier
            let envFlags = package.environment.flatMap { ["-e", $0.name] }
            config["command"] = .string("docker")
            config["args"] = .array((["run", "-i", "--rm"] + envFlags + [image] + package.packageArguments).map(JSONValue.string))
        default:
            config["command"] = .string(package.runtimeHint ?? "npx")
            let runtime = package.runtimeArguments.isEmpty ? ["-y"] : package.runtimeArguments
            config["args"] = .array((runtime + [versioned] + package.packageArguments).map(JSONValue.string))
        }
        if !package.environment.isEmpty {
            config["env"] = .object(JSONObject(package.environment.map { variable in
                let value = variable.isSecret || variable.defaultValue == nil ? "${\(variable.name)}" : variable.defaultValue!
                return .init(key: variable.name, value: .string(value))
            }))
        }
        return config
    }
}

public enum MCPRegistry {
    public static let baseURL = "https://registry.modelcontextprotocol.io/v0/servers"

    /// One page of results (latest versions only).
    public static func search(_ query: String, cursor: String? = nil, limit: Int = 30) async throws -> (servers: [RegistryServer], next: String?) {
        var components = URLComponents(string: baseURL)!
        var items = [URLQueryItem(name: "limit", value: String(limit)), URLQueryItem(name: "version", value: "latest")]
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { items.append(URLQueryItem(name: "search", value: trimmed)) }
        if let cursor { items.append(URLQueryItem(name: "cursor", value: cursor)) }
        components.queryItems = items
        var request = URLRequest(url: components.url!)
        request.setValue("AgentDeck", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw GitHubError(status: http.statusCode, url: baseURL)
        }
        return try parse(data)
    }

    static func parse(_ data: Data) throws -> (servers: [RegistryServer], next: String?) {
        let root = try JSONValue.parse(data)
        let servers = (root["servers"]?.arrayValue ?? []).compactMap(RegistryServer.init(json:))
        return (servers, root["metadata"]?["nextCursor"]?.stringValue)
    }
}
