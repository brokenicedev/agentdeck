import Foundation

public enum MCPBInstallError: Error, CustomStringConvertible, Sendable {
    case missingDownloadURL
    case downloadFailed(Int)
    case unzipFailed(Int)
    case manifestNotFound

    public var description: String {
        switch self {
        case .missingDownloadURL: tr("No .mcpb download URL for this extension.")
        case .downloadFailed(let code): tr("Download failed (HTTP {1}).", String(code))
        case .unzipFailed(let code): tr("Could not extract the .mcpb package (code {1}).", String(code))
        case .manifestNotFound: tr("manifest.json not found in the extension package.")
        }
    }
}

/// Downloads and extracts Claude Desktop `.mcpb` bundles (zip) for use in local MCP configs.
public enum MCPBInstaller {
    public static func extensionsDirectory() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "AgentDeck/mcp-extensions")
    }

  /// Installs an extension and returns the folder plus resolved MCP configuration.
    public static func install(_ connector: ClaudeConnector) async throws -> (root: URL, config: JSONObject) {
        guard connector.kind == .desktopExtension else {
            return (extensionsDirectory(), connector.configuration())
        }
        guard let urlString = connector.mcpbDownloadURL, let url = URL(string: urlString) else {
            throw MCPBInstallError.missingDownloadURL
        }
        var request = URLRequest(url: url)
        request.setValue("AgentDeck", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 120
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw MCPBInstallError.downloadFailed(http.statusCode)
        }
        let folder = extensionsDirectory().appending(path: connector.id)
        try? FileManager.default.removeItem(at: folder)
        let archive = FileManager.default.temporaryDirectory
            .appending(path: "agentdeck-\(UUID().uuidString).mcpb")
        try data.write(to: archive, options: .atomic)
        defer { try? FileManager.default.removeItem(at: archive) }
        try unzip(archive, to: folder)
        let manifestURL = folder.appending(path: "manifest.json")
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            throw MCPBInstallError.manifestNotFound
        }
        let manifest = try JSONValue.parse(Data(contentsOf: manifestURL))
        let config = try resolvedConfig(manifest: manifest, root: folder)
        return (folder, config)
    }

    static func resolvedConfig(manifest: JSONValue, root: URL) throws -> JSONObject {
        if let mcp = manifest["server"]?["mcp_config"]?.objectValue {
            return substituteDirectory(mcp, root: root)
        }
        return ClaudeConnector(
            id: "temp", name: "temp", summary: nil, kind: .desktopExtension
        ).configuration(extensionRoot: root)
    }

    static func substituteDirectory(_ object: JSONObject, root: URL) -> JSONObject {
        JSONObject(object.entries.map { entry in
            switch entry.value {
            case .string(let string):
                let path = string
                    .replacingOccurrences(of: "${__dirname}", with: root.path)
                    .replacingOccurrences(of: "$__dirname", with: root.path)
                return .init(key: entry.key, value: .string(path))
            case .array(let values):
                let mapped = values.map { value -> JSONValue in
                    guard case .string(let string) = value else { return value }
                    let path = string
                        .replacingOccurrences(of: "${__dirname}", with: root.path)
                        .replacingOccurrences(of: "$__dirname", with: root.path)
                    return .string(path)
                }
                return .init(key: entry.key, value: .array(mapped))
            case .object(let nested):
                return .init(key: entry.key, value: .object(substituteDirectory(nested, root: root)))
            default:
                return entry
            }
        })
    }

    private static func unzip(_ archive: URL, to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-oq", archive.path, "-d", directory.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw MCPBInstallError.unzipFailed(Int(process.terminationStatus)) }
    }
}