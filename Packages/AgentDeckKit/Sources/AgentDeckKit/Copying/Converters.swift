import Foundation

/// Converts an MCP server configuration between the formats of the various tools.
public enum MCPConverter {
    public struct Result: Sendable {
        public var config: JSONObject
        public var notes: [String]
        /// Why the conversion isn't possible.
        public var blocked: String?
    }

    /// Cursor/VS Code variables that must not be treated as environment variables.
    private static let editorVariables: Set<String> = [
        "workspaceFolder", "workspaceFolderBasename", "userHome", "pathSeparator",
    ]

    public static func convert(_ input: JSONObject, from source: ToolID, to target: ToolID) -> Result {
        guard source != target else { return Result(config: input, notes: [], blocked: nil) }
        var config = input
        var notes: [String] = []

        // Normalize: Codex uses `http_headers`, the others `headers`.
        if source == .codex, let headers = config["http_headers"] {
            config["http_headers"] = nil
            config["headers"] = headers
        }
        let url = config["url"]?.stringValue ?? config["serverUrl"]?.stringValue
        let isRemote = url != nil

        switch target {
        case .claudeCode:
            if isRemote, config["type"] == nil {
                let type = url?.hasSuffix("/sse") == true ? "sse" : "http"
                config["type"] = .string(type)
                notes.append(tr("Added \"type\": \"{1}\", required by Claude Code for remote servers.", type))
            }
        case .cursor:
            break
        case .claudeDesktop:
            if isRemote {
                return Result(
                    config: config, notes: notes,
                    blocked: tr("Claude Desktop only accepts local servers (command) in its configuration file: remote ones are added as connectors in the app.")
                )
            }
            config["type"] = nil
        case .codex:
            if config["type"] != nil {
                config["type"] = nil
                notes.append(tr("Removed \"type\": Codex infers it from command/url."))
            }
            if let headers = config["headers"] {
                config["headers"] = nil
                config["http_headers"] = headers
                notes.append(tr("headers → http_headers (Codex format)."))
            }
        }

        // Environment variable syntax.
        var changed = false
        let converted = rewriteStrings(.object(config)) { string in
            let rewritten = rewriteVariables(string, to: target)
            if rewritten != string { changed = true }
            return rewritten
        }
        if changed {
            notes.append(target == .cursor
                ? tr("Variables converted from ${VAR} to ${env:VAR} (Cursor syntax).")
                : tr("Variables converted from ${env:VAR} to ${VAR} (Claude Code syntax)."))
        }
        let output = converted.objectValue ?? config
        if target == .codex || target == .claudeDesktop,
           JSONValue.object(output).serialized().contains("${") {
            notes.append(tr("{1} doesn't expand ${…} variables: check the values after copying.", target.displayName))
        }
        return Result(config: output, notes: notes, blocked: nil)
    }

    private static func rewriteStrings(_ value: JSONValue, _ transform: (String) -> String) -> JSONValue {
        switch value {
        case .string(let string):
            return .string(transform(string))
        case .array(let array):
            return .array(array.map { rewriteStrings($0, transform) })
        case .object(let object):
            return .object(JSONObject(object.entries.map {
                .init(key: $0.key, value: rewriteStrings($0.value, transform))
            }))
        default:
            return value
        }
    }

    static func rewriteVariables(_ string: String, to target: ToolID) -> String {
        guard string.contains("${") else { return string }
        switch target {
        case .claudeCode:
            return string.replacing(/\$\{env:([A-Za-z_][A-Za-z0-9_]*)\}/) { match in
                "${\(match.output.1)}"
            }
        case .cursor:
            return string.replacing(/\$\{([A-Za-z_][A-Za-z0-9_]*)\}/) { match in
                let name = String(match.output.1)
                return editorVariables.contains(name) ? String(match.output.0) : "${env:\(name)}"
            }
        default:
            return string
        }
    }
}

/// Converts rules between the Cursor format (`.mdc` with `globs`/`alwaysApply`) and Claude Code (`.md` with `paths`).
public enum RuleConverter {
    public static func convert(_ text: String, from source: ToolID, to target: ToolID) -> (text: String, notes: [String]) {
        guard source != target else { return (text, []) }
        let frontmatter = Frontmatter.parse(text)
        let body = frontmatter.hasFrontmatter
            ? frontmatter.body.drop(while: { $0 == "\n" }).description
            : text
        let description = frontmatter.fields["description"].flatMap { $0.isEmpty ? nil : $0 }

        if target == .cursor {
            let paths = frontmatter.list("paths")
            let header = [
                "---",
                "description: " + (description.map(Frontmatter.quote) ?? ""),
                "globs: " + paths.joined(separator: ","),
                "alwaysApply: " + (paths.isEmpty ? "true" : "false"),
                "---",
            ]
            let note = paths.isEmpty
                ? tr("Becomes an always-on Cursor rule (alwaysApply: true).")
                : tr("paths → globs ({1} patterns).", String(paths.count))
            return (header.joined(separator: "\n") + "\n\n" + body, [note])
        }

        // To Claude Code (and other markdown-based tools).
        let globs = frontmatter.list("globs")
        let alwaysApply = frontmatter.fields["alwaysApply"]?.lowercased() == "true"
        var notes: [String] = []
        var header: [String] = []
        if !globs.isEmpty && !alwaysApply {
            header = ["---", "paths:"] + globs.map { "  - " + Frontmatter.quote($0) } + ["---", ""]
            notes.append(tr("globs → paths ({1} patterns).", String(globs.count)))
        } else if !alwaysApply && frontmatter.hasFrontmatter {
            notes.append(description != nil
                ? tr("In Cursor the agent applied this rule based on its description: in {1} it will always be loaded.", target.displayName)
                : tr("In Cursor this rule was manual: in {1} it will always be loaded.", target.displayName))
        }
        if let description, globs.isEmpty || alwaysApply {
            notes.append(tr("The description \"{1}\" has no equivalent and was left out.", description))
        }
        return (header.joined(separator: "\n") + body, notes)
    }
}
