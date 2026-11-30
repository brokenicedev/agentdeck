import Foundation

/// Map of where each tool reads its configuration.
///
/// The app's "source of truth": adding a tool or a path means adding lines here.
/// Order matters: for each (tool, kind, scope) the first rule with `isCopyTarget` is the default
/// destination when copying an item to that tool.
public enum Catalog {
    private static func rule(
        _ tool: ToolID, _ scope: RuleScope, _ kind: ItemKind, _ path: String, _ format: SourceFormat,
        key: [String] = [], origin: RuleOrigin = .native, readOnly: Bool = false,
        target: Bool = true, label: String? = nil, enabled: Bool = true
    ) -> ReadRule {
        ReadRule(
            tool: tool, kind: kind, scope: scope, path: path, format: format, keyPath: key,
            origin: origin, readOnly: readOnly, isCopyTarget: target, label: label, enabledByDefault: enabled
        )
    }

    public static let defaultRules: [ReadRule] = [
        // MARK: Claude Code — global
        rule(.claudeCode, .global, .mcp, "~/.claude.json", .mcpJSON, key: ["mcpServers"], label: "user"),
        rule(.claudeCode, .global, .skill, "~/.claude/skills", .skillsDirectory),
        rule(.claudeCode, .global, .instruction, "~/.claude/CLAUDE.md", .file),
        rule(.claudeCode, .global, .rule, "~/.claude/rules", .markdownDirectory),
        rule(.claudeCode, .global, .agent, "~/.claude/agents", .markdownDirectory),
        rule(.claudeCode, .global, .command, "~/.claude/commands", .markdownDirectory),

        // MARK: Claude Code — project
        rule(.claudeCode, .project, .mcp, ".mcp.json", .mcpJSON, key: ["mcpServers"], label: "shared"),
        rule(.claudeCode, .project, .mcp, "~/.claude.json", .mcpJSON, key: ["projects", "$PROJECT", "mcpServers"],
             target: false, label: "local"),
        rule(.claudeCode, .project, .skill, ".claude/skills", .skillsDirectory),
        rule(.claudeCode, .project, .instruction, "CLAUDE.md", .file),
        rule(.claudeCode, .project, .instruction, ".claude/CLAUDE.md", .file, target: false),
        rule(.claudeCode, .project, .instruction, "CLAUDE.local.md", .file, target: false, label: "personal"),
        rule(.claudeCode, .project, .rule, ".claude/rules", .markdownDirectory),
        rule(.claudeCode, .project, .agent, ".claude/agents", .markdownDirectory),
        rule(.claudeCode, .project, .command, ".claude/commands", .markdownDirectory),
        rule(.claudeCode, .project, .instruction, "AGENTS.md", .file, origin: .compat, target: false, enabled: false),

        // MARK: Cursor — global
        rule(.cursor, .global, .mcp, "~/.cursor/mcp.json", .mcpJSON, key: ["mcpServers"]),
        rule(.cursor, .global, .skill, "~/.cursor/skills", .skillsDirectory),
        rule(.cursor, .global, .skill, "~/.cursor/skills-cursor", .skillsDirectory, readOnly: true, target: false,
             label: "built-in"),
        rule(.cursor, .global, .agent, "~/.cursor/agents", .markdownDirectory),
        rule(.cursor, .global, .command, "~/.cursor/commands", .markdownDirectory),
        // Shared folder of the `skills` CLI (skills.sh), read natively by Cursor.
        rule(.cursor, .global, .skill, "~/.agents/skills", .skillsDirectory, target: false, label: "shared"),
        rule(.cursor, .global, .skill, "~/.claude/skills", .skillsDirectory, origin: .compat, target: false),
        rule(.cursor, .global, .skill, "~/.codex/skills", .skillsDirectory, origin: .compat, target: false),

        // MARK: Cursor — project
        rule(.cursor, .project, .mcp, ".cursor/mcp.json", .mcpJSON, key: ["mcpServers"]),
        rule(.cursor, .project, .rule, ".cursor/rules", .markdownDirectory),
        rule(.cursor, .project, .rule, ".cursorrules", .file, target: false, label: "legacy"),
        rule(.cursor, .project, .instruction, "AGENTS.md", .file),
        rule(.cursor, .project, .skill, ".cursor/skills", .skillsDirectory),
        rule(.cursor, .project, .agent, ".cursor/agents", .markdownDirectory),
        rule(.cursor, .project, .command, ".cursor/commands", .markdownDirectory),
        rule(.cursor, .project, .skill, ".agents/skills", .skillsDirectory, target: false, label: "shared"),
        rule(.cursor, .project, .skill, ".claude/skills", .skillsDirectory, origin: .compat, target: false),
        rule(.cursor, .project, .skill, ".codex/skills", .skillsDirectory, origin: .compat, target: false),
        rule(.cursor, .project, .instruction, "CLAUDE.md", .file, origin: .compat, target: false, enabled: false),

        // MARK: Codex — global
        rule(.codex, .global, .mcp, "~/.codex/config.toml", .mcpTOML, key: ["mcp_servers"]),
        rule(.codex, .global, .instruction, "~/.codex/AGENTS.md", .file),
        // Codex reads skills from `.agents/skills` (the shared folder); `.codex/skills` is the older location.
        rule(.codex, .global, .skill, "~/.agents/skills", .skillsDirectory, label: "shared"),
        rule(.codex, .global, .skill, "~/.codex/skills", .skillsDirectory, target: false, label: "legacy"),

        // MARK: Codex — project
        rule(.codex, .project, .instruction, "AGENTS.md", .file),
        rule(.codex, .project, .mcp, ".codex/config.toml", .mcpTOML, key: ["mcp_servers"]),
        rule(.codex, .project, .skill, ".agents/skills", .skillsDirectory, label: "shared"),
        rule(.codex, .project, .skill, ".codex/skills", .skillsDirectory, target: false, label: "legacy"),

        // MARK: Claude Desktop — global only
        rule(.claudeDesktop, .global, .mcp, "~/Library/Application Support/Claude/claude_desktop_config.json",
             .mcpJSON, key: ["mcpServers"]),
    ]

    /// All rules (default and custom) with their enabled state.
    public static func allRules(state: AppState) -> [(rule: ReadRule, enabled: Bool)] {
        (defaultRules + state.customRules).map { rule in
            (rule, state.ruleOverrides[rule.id] ?? rule.enabledByDefault)
        }
    }

    public static func effectiveRules(state: AppState) -> [ReadRule] {
        allRules(state: state).filter(\.enabled).map(\.rule)
    }

    /// Default location where an item of `kind` is written for `tool`.
    public static func writeRule(kind: ItemKind, tool: ToolID, scope: RuleScope, rules: [ReadRule]) -> ReadRule? {
        rules.first {
            $0.tool == tool && $0.kind == kind && $0.scope == scope
                && $0.origin == .native && !$0.readOnly && $0.isCopyTarget
        }
    }

    /// Format for a custom rule, inferred from kind and path.
    public static func inferredFormat(kind: ItemKind, path: String) -> (SourceFormat, [String]) {
        let ext = (path as NSString).pathExtension.lowercased()
        switch kind {
        case .mcp:
            return ext == "toml" ? (.mcpTOML, ["mcp_servers"]) : (.mcpJSON, ["mcpServers"])
        case .skill:
            return (.skillsDirectory, [])
        case .instruction:
            return (.file, [])
        case .rule, .agent, .command:
            return ext.isEmpty ? (.markdownDirectory, []) : (.file, [])
        }
    }
}
