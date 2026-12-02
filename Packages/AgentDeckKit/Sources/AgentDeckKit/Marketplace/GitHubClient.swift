import Foundation
import Security

/// GitHub refused more API requests until `resetDate`.
public struct GitHubRateLimited: Error, Sendable {
    public let resetDate: Date?
}

public struct GitHubError: Error, CustomStringConvertible, Sendable {
    public let status: Int
    public let url: String
    public var description: String { tr("GitHub answered {1} for {2}", String(status), url) }
}

/// A repository reference, optionally narrowed to a branch and a sub-folder.
public struct GitHubRef: Codable, Hashable, Sendable, Identifiable {
    public var owner: String
    public var repo: String
    public var branch: String?
    public var path: String?

    public init(owner: String, repo: String, branch: String? = nil, path: String? = nil) {
        self.owner = owner
        self.repo = repo
        self.branch = branch
        self.path = path
    }

    public var id: String { "\(owner)/\(repo)" + (path.map { "/\($0)" } ?? "") }
    public var displayName: String { "\(owner)/\(repo)" + (path.map { "/\($0)" } ?? "") }

    /// Parses `owner/repo`, `https://github.com/owner/repo` or `https://github.com/owner/repo/tree/branch/path`.
    public static func parse(_ text: String) -> GitHubRef? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["https://", "http://", "www.", "github.com/"] where value.hasPrefix(prefix) {
            value.removeFirst(prefix.count)
        }
        if value.hasPrefix("github.com/") { value.removeFirst("github.com/".count) }
        if value.hasSuffix(".git") { value.removeLast(4) }
        let parts = value.split(separator: "/").map(String.init)
        guard parts.count >= 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
        var ref = GitHubRef(owner: parts[0], repo: parts[1])
        if parts.count >= 4, parts[2] == "tree" || parts[2] == "blob" {
            ref.branch = parts[3]
            let rest = parts.dropFirst(4).joined(separator: "/")
            ref.path = rest.isEmpty ? nil : rest
        }
        return ref
    }
}

/// A repository found by a GitHub search.
public struct GitHubRepository: Hashable, Sendable, Identifiable {
    public var ref: GitHubRef
    public var summary: String?
    public var stars: Int
    public var url: URL?
    public var id: String { ref.id }
}

public struct GitHubTreeEntry: Hashable, Sendable {
    public var path: String
    public var isFile: Bool
}

/// Minimal GitHub client: one API call per repository listing, file contents from raw URLs
/// (not counted against the API limit), ETag cache so unchanged data costs nothing.
public actor GitHubClient {
    private let session: URLSession
    private let cacheDirectory: URL
    private let token: String?
    /// Set when GitHub rate-limits us; cached data keeps being served meanwhile.
    public private(set) var rateLimitedUntil: Date?

    public init(token: String?, cacheDirectory: URL) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        self.session = URLSession(configuration: configuration)
        self.token = token
        self.cacheDirectory = cacheDirectory.appending(path: "github")
    }

    public func defaultBranch(_ ref: GitHubRef) async throws -> String {
        if let branch = ref.branch { return branch }
        let data = try await api("https://api.github.com/repos/\(ref.owner)/\(ref.repo)")
        return (try? JSONValue.parse(data))?["default_branch"]?.stringValue ?? "main"
    }

    /// Every file and folder of the repository at `branch` (one API request).
    public func tree(_ ref: GitHubRef, branch: String) async throws -> [GitHubTreeEntry] {
        let data = try await api("https://api.github.com/repos/\(ref.owner)/\(ref.repo)/git/trees/\(branch)?recursive=1")
        let entries = (try? JSONValue.parse(data))?["tree"]?.arrayValue ?? []
        return entries.compactMap { entry in
            guard let path = entry["path"]?.stringValue else { return nil }
            return GitHubTreeEntry(path: path, isFile: entry["type"]?.stringValue == "blob")
        }
    }

    /// Repositories matching `query` (GitHub search, best match first).
    /// The search API has its own limit (10 requests a minute without a token, 30 with one).
    public func searchRepositories(_ query: String, limit: Int = 12) async throws -> [GitHubRepository] {
        var components = URLComponents(string: "https://api.github.com/search/repositories")!
        components.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "per_page", value: String(limit))]
        guard let url = components.url?.absoluteString else { return [] }
        let data = try await api(url)
        let items = (try? JSONValue.parse(data))?["items"]?.arrayValue ?? []
        return items.compactMap { item in
            guard let fullName = item["full_name"]?.stringValue, let ref = GitHubRef.parse(fullName) else { return nil }
            return GitHubRepository(
                ref: ref, summary: item["description"]?.stringValue,
                stars: item["stargazers_count"].flatMap { if case .number(let n) = $0 { Int(n) } else { nil } } ?? 0,
                url: item["html_url"]?.stringValue.flatMap(URL.init(string:))
            )
        }
    }

    /// Content of a file through raw.githubusercontent.com.
    public func raw(_ ref: GitHubRef, branch: String, path: String) async throws -> Data {
        let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        return try await fetch("https://raw.githubusercontent.com/\(ref.owner)/\(ref.repo)/\(branch)/\(encoded)", isAPI: false)
    }

    private func api(_ url: String) async throws -> Data {
        try await fetch(url, isAPI: true)
    }

    private func cacheFile(for url: String) -> URL {
        let safe = url.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : "_" }
        return cacheDirectory.appending(path: String(String(safe).suffix(180)))
    }

    private func fetch(_ urlString: String, isAPI: Bool) async throws -> Data {
        guard let url = URL(string: urlString) else { throw GitHubError(status: 0, url: urlString) }
        let cache = cacheFile(for: urlString)
        let cached = try? Data(contentsOf: cache)
        let etagFile = cache.appendingPathExtension("etag")

        // While rate-limited, serve the cache without asking.
        if isAPI, let until = rateLimitedUntil, until > Date() {
            if let cached { return cached }
            throw GitHubRateLimited(resetDate: until)
        }

        var request = URLRequest(url: url)
        request.setValue("AgentDeck", forHTTPHeaderField: "User-Agent")
        if isAPI { request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept") }
        if let token, !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if cached != nil, let etag = try? String(contentsOf: etagFile, encoding: .utf8) {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw GitHubError(status: 0, url: urlString) }
        switch http.statusCode {
        case 200:
            try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            try? data.write(to: cache, options: .atomic)
            if let etag = http.value(forHTTPHeaderField: "ETag") {
                try? etag.write(to: etagFile, atomically: true, encoding: .utf8)
            }
            return data
        case 304:
            if let cached { return cached }
            throw GitHubError(status: 304, url: urlString)
        case let code where code == 429 || (code == 403 && http.value(forHTTPHeaderField: "x-ratelimit-remaining") == "0"):
            let reset = http.value(forHTTPHeaderField: "x-ratelimit-reset").flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
            rateLimitedUntil = reset ?? Date().addingTimeInterval(3600)
            if let cached { return cached }
            throw GitHubRateLimited(resetDate: rateLimitedUntil)
        default:
            throw GitHubError(status: http.statusCode, url: urlString)
        }
    }
}

/// GitHub access token: saved in the Keychain, or borrowed from an authenticated `gh` CLI.
public enum GitHubAuth {
    private static let service = "AgentDeck GitHub token"

    public enum Source: Sendable { case keychain, ghCLI }

    public static func token(allowGH: Bool = true) -> (token: String, source: Source)? {
        if let saved = keychainToken() { return (saved, .keychain) }
        if allowGH, let gh = ghToken() { return (gh, .ghCLI) }
        return nil
    }

    public static func keychainToken() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    public static func saveToken(_ token: String) -> Bool {
        deleteToken()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecValueData as String: Data(token.utf8),
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    public static func deleteToken() {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        SecItemDelete(query as CFDictionary)
    }

    /// `gh auth token`, if the GitHub CLI is installed and logged in.
    public static func ghToken() -> String? {
        let candidates = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"]
        guard let path = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["auth", "token"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }
        guard process.terminationStatus == 0 else { return nil }
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return output?.isEmpty == false ? output : nil
    }

    public static var isGHInstalled: Bool {
        ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"].contains { FileManager.default.isExecutableFile(atPath: $0) }
    }
}
