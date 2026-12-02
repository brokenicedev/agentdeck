import Foundation

/// An agent's definition, independent of the tool and folder it was saved in.
public struct AgentDefinition: Hashable, Sendable {
    public var name: String
    public var description: String
    /// The agent's instructions (the markdown body).
    public var prompt: String
    /// Tools it may use (Claude Code names, e.g. Read, Grep). Empty = all.
    public var tools: [String]
    public var model: String?

    public init(name: String, description: String, prompt: String, tools: [String] = [], model: String? = nil) {
        self.name = name
        self.description = description
        self.prompt = prompt
        self.tools = tools
        self.model = model
    }

    /// Reads an agent markdown file (frontmatter: name, description, tools, model).
    public init(name: String, text: String) {
        let frontmatter = Frontmatter.parse(text)
        self.name = frontmatter.fields["name"].flatMap { $0.isEmpty ? nil : $0 } ?? name
        description = frontmatter.fields["description"] ?? ""
        prompt = (frontmatter.hasFrontmatter ? frontmatter.body : text).trimmingCharacters(in: .whitespacesAndNewlines)
        tools = frontmatter.list("tools")
        model = frontmatter.fields["model"].flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// Runs an agent in a terminal session, with any installed tool, in any folder.
///
/// The definition is passed at launch, so the agent doesn't need to be installed in that tool or project:
/// - Claude Code: `claude --agents '<json>' --agent <name> "<task>"` runs the session as that agent
///   (with its tools and model).
/// - Cursor (`cursor-agent`) and Codex (`codex`) have no agent option: the session starts with the agent's
///   instructions followed by the task.
public enum AgentLauncher {
    /// Tools that can run agents from the command line.
    public static let supportedTools: [ToolID] = [.claudeCode, .cursor, .codex]

    public static func executableNames(for tool: ToolID) -> [String] {
        switch tool {
        case .claudeCode: ["claude"]
        case .cursor: ["cursor-agent", "agent"]
        case .codex: ["codex"]
        case .claudeDesktop: []
        }
    }

    /// Absolute path of the tool's CLI, searched in the usual install locations.
    public static func executable(for tool: ToolID, home: URL) -> URL? {
        findExecutable(names: executableNames(for: tool), home: home)
    }

    /// Absolute path of the first of `names` found in the usual install locations
    /// (also global npm installs under nvm).
    public static func findExecutable(names: [String], home: URL) -> URL? {
        let directories = [
            home.appending(path: ".local/bin").path, "/opt/homebrew/bin", "/usr/local/bin",
            home.appending(path: ".claude/local").path, home.appending(path: ".cursor/bin").path,
            home.appending(path: ".npm-global/bin").path, home.appending(path: ".bun/bin").path,
            home.appending(path: ".volta/bin").path,
        ]
        let fm = FileManager.default
        for name in names {
            for directory in directories {
                let path = "\(directory)/\(name)"
                if fm.isExecutableFile(atPath: path) { return URL(fileURLWithPath: path) }
            }
            // Node version managers (e.g. a global npm install).
            let nvm = home.appending(path: ".nvm/versions/node")
            if let versions = try? fm.contentsOfDirectory(atPath: nvm.path) {
                for version in versions.sorted().reversed() {
                    let path = nvm.appending(path: "\(version)/bin/\(name)").path
                    if fm.isExecutableFile(atPath: path) { return URL(fileURLWithPath: path) }
                }
            }
        }
        return nil
    }

    /// Quotes a value for a POSIX shell.
    public static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Claude Code's `--agents` JSON for one agent.
    static func claudeAgentsJSON(_ agent: AgentDefinition) -> String {
        var definition: [String: Any] = ["description": agent.description.isEmpty ? agent.name : agent.description,
                                         "prompt": agent.prompt]
        if !agent.tools.isEmpty { definition["tools"] = agent.tools }
        if let model = agent.model { definition["model"] = model }
        let data = (try? JSONSerialization.data(withJSONObject: [agent.name: definition], options: [.sortedKeys])) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    /// First message for tools without an agent option: the agent's instructions, then the task.
    static func inlinePrompt(_ agent: AgentDefinition, task: String) -> String {
        var text = "Act as the “\(agent.name)” agent and follow these instructions.\n\n\(agent.prompt)\n\n"
        text += task.isEmpty ? "Ask me what to do." : "Task: \(task)"
        return text
    }

    /// The command line that runs `agent` with `tool` in `directory`, or nil if the tool can't run agents.
    public static func command(tool: ToolID, executable: URL, agent: AgentDefinition, task: String, directory: URL) -> String? {
        let task = task.trimmingCharacters(in: .whitespacesAndNewlines)
        let cd = "cd " + shellQuote(directory.path) + " && "
        switch tool {
        case .claudeCode:
            var parts = [shellQuote(executable.path), "--agents", shellQuote(claudeAgentsJSON(agent)), "--agent", shellQuote(agent.name)]
            if !task.isEmpty { parts.append(shellQuote(task)) }
            return cd + parts.joined(separator: " ")
        case .cursor, .codex:
            return cd + shellQuote(executable.path) + " " + shellQuote(inlinePrompt(agent, task: task))
        case .claudeDesktop:
            return nil
        }
    }

    /// Writes a `.command` script that Terminal runs when opened. The shell stays open afterwards.
    public static func scriptFile(command: String, title: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "agentdeck-run")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let safeTitle = title.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : "-" }
        let url = folder.appending(path: "\(String(safeTitle))-\(UUID().uuidString.prefix(6)).command")
        let script = """
        #!/bin/zsh -l
        # Started by AgentDeck
        printf '\\033]0;%s\\007' \(shellQuote(title))
        \(command)
        exec $SHELL -l
        """
        try script.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }
}
