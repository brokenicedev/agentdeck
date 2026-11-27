import Foundation
import Testing
@testable import AgentDeckKit

@Suite("JSON")
struct JSONTests {
    @Test func roundTripPreservesOrderAndNumbers() throws {
        let source = """
        {
          "zeta": 1.50,
          "alpha": {
            "nested": [
              true,
              null,
              "a\\"b"
            ]
          },
          "emoji": "😀",
          "empty": {}
        }
        """
        let value = try JSONValue.parse(source)
        #expect(value.serialized() == source)
        #expect(value.objectValue?.keys == ["zeta", "alpha", "emoji", "empty"])
    }

    @Test func setValueKeepsOtherKeys() throws {
        var root = try #require(try JSONValue.parse(#"{"a":1,"projects":{"/x":{"keep":true}}}"#).objectValue)
        root.setValue(.object(JSONObject([.init(key: "command", value: .string("npx"))])),
                      at: ["projects", "/x", "mcpServers", "srv"])
        #expect(root.value(at: ["a"]) == .number("1"))
        #expect(root.value(at: ["projects", "/x", "keep"]) == .bool(true))
        #expect(root.value(at: ["projects", "/x", "mcpServers", "srv", "command"]) == .string("npx"))
    }

    @Test func equivalenceIgnoresKeyOrder() throws {
        let a = try JSONValue.parse(#"{"a":1,"b":[1,2]}"#)
        let b = try JSONValue.parse(#"{"b":[1,2],"a":1}"#)
        #expect(a.isEquivalent(to: b))
    }
}

@Suite("TOML")
struct TOMLTests {
    let config = """
    model = "gpt-5"

    [desktop]
    open = true # commento

    [mcp_servers.node_repl]
    command = "node"
    args = [
      "repl.js",
      "--flag",
    ]

    [mcp_servers.node_repl.env]
    TOKEN = "abc"

    [mcp_servers."my server"]
    url = 'https://example.com/mcp'
    """

    @Test func parsesMCPServers() throws {
        let root = try MiniTOML.parse(config)
        let servers = try #require(root["mcp_servers"]?.objectValue)
        #expect(servers.keys == ["node_repl", "my server"])
        #expect(servers["node_repl"]?["args"]?.arrayValue?.count == 2)
        #expect(servers["node_repl"]?["env"]?["TOKEN"] == .string("abc"))
        #expect(servers["my server"]?["url"] == .string("https://example.com/mcp"))
        #expect(root["desktop"]?["open"] == .bool(true))
    }

    @Test func removesOnlyTargetTables() throws {
        let text = TOMLWriter.removingTables(withPrefix: ["mcp_servers", "node_repl"], from: config)
        let root = try MiniTOML.parse(text)
        #expect(root["mcp_servers"]?.objectValue?.keys == ["my server"])
        #expect(root["model"] == .string("gpt-5"))
    }

    @Test func writtenTableParsesBack() throws {
        let config = try #require(try JSONValue.parse(#"{"command":"npx","args":["-y","pkg"],"env":{"A":"1"}}"#).objectValue)
        let table = TOMLWriter.mcpServerTable(name: "playwright", config: config)
        let root = try MiniTOML.parse(table)
        #expect(root.value(at: ["mcp_servers", "playwright"])?.objectValue?.isEquivalent(to: config) == true)
    }
}

@Suite("Frontmatter and conversions")
struct ConversionTests {
    @Test func toleratesCursorGlobs() {
        let fm = Frontmatter.parse("---\ndescription: TS rules\nglobs: src/**/*.ts, *.tsx\nalwaysApply: false\n---\nUse strict.")
        #expect(fm.list("globs") == ["src/**/*.ts", "*.tsx"])
        #expect(fm.fields["description"] == "TS rules")
        #expect(fm.body == "Use strict.")
    }

    @Test func blockScalarDescription() {
        let fm = Frontmatter.parse("---\nname: x\ndescription: >\n  line one\n  line two\n---\n")
        #expect(fm.fields["description"] == "line one line two")
    }

    @Test func cursorRuleToClaude() {
        let rule = "---\ndescription: TS\nglobs: src/**/*.ts\nalwaysApply: false\n---\nUse strict."
        let result = RuleConverter.convert(rule, from: .cursor, to: .claudeCode)
        #expect(result.text == "---\npaths:\n  - \"src/**/*.ts\"\n---\nUse strict.")
        let back = RuleConverter.convert(result.text, from: .claudeCode, to: .cursor)
        #expect(back.text.contains("globs: src/**/*.ts"))
        #expect(back.text.contains("alwaysApply: false"))
    }

    @Test func mcpCursorToClaudeAddsTypeAndRewritesEnv() throws {
        let config = try #require(try JSONValue.parse(#"{"url":"https://x.dev/mcp","headers":{"Authorization":"Bearer ${env:TOKEN}"}}"#).objectValue)
        let result = MCPConverter.convert(config, from: .cursor, to: .claudeCode)
        #expect(result.config["type"] == .string("http"))
        #expect(result.config["headers"]?["Authorization"] == .string("Bearer ${TOKEN}"))
    }

    @Test func mcpRemoteToDesktopIsBlocked() throws {
        let config = try #require(try JSONValue.parse(#"{"url":"https://x.dev/mcp"}"#).objectValue)
        #expect(MCPConverter.convert(config, from: .cursor, to: .claudeDesktop).blocked != nil)
    }

    @Test func cursorKeepsEditorVariables() {
        #expect(MCPConverter.rewriteVariables("${workspaceFolder}/${API}", to: .cursor) == "${workspaceFolder}/${env:API}")
    }
}

@Suite("Scanning and copying")
struct ScanAndCopyTests {
    func makeSandbox() throws -> (home: URL, project: URL) {
        let root = FileManager.default.temporaryDirectory.appending(path: "agentdeck-\(UUID().uuidString)")
        let home = root.appending(path: "home")
        let project = root.appending(path: "project")
        let fm = FileManager.default
        try fm.createDirectory(at: home.appending(path: ".claude/skills/deploy"), withIntermediateDirectories: true)
        try fm.createDirectory(at: home.appending(path: ".cursor"), withIntermediateDirectories: true)
        try fm.createDirectory(at: project.appending(path: ".cursor/rules"), withIntermediateDirectories: true)
        try "---\nname: deploy\ndescription: Deploys the app\n---\nSteps…".write(
            to: home.appending(path: ".claude/skills/deploy/SKILL.md"), atomically: true, encoding: .utf8)
        try #"{"mcpServers":{"pw":{"command":"npx","args":["pw"]}}}"#.write(
            to: home.appending(path: ".cursor/mcp.json"), atomically: true, encoding: .utf8)
        try "---\ndescription: TS\nglobs: *.ts\n---\nstrict".write(
            to: project.appending(path: ".cursor/rules/ts.mdc"), atomically: true, encoding: .utf8)
        try "# Project".write(to: project.appending(path: "AGENTS.md"), atomically: true, encoding: .utf8)
        return (home, project)
    }

    let allTools = Set(ToolID.allCases)
    let rules = Catalog.effectiveRules(state: AppState())

    @Test func globalScanFindsSharedSkill() throws {
        let (home, _) = try makeSandbox()
        let result = Scanner.scan(scope: .global, rules: rules, installed: allTools, home: home)
        let skill = try #require(result.items.first { $0.kind == .skill })
        #expect(skill.name == "deploy")
        #expect(skill.summary == "Deploys the app")
        // ~/.claude/skills is read by Claude Code (native) and by Cursor (compatibility).
        #expect(skill.readers == [.claudeCode, .cursor])
        #expect(skill.location.owner == .claudeCode)
        #expect(result.items.contains { $0.kind == .mcp && $0.name == "pw" })
    }

    @Test func projectScanSharesAgentsMd() throws {
        let (home, project) = try makeSandbox()
        let result = Scanner.scan(scope: .project(project.path), rules: rules, installed: allTools, home: home)
        let agents = try #require(result.items.first { $0.name == "AGENTS.md" })
        #expect(agents.readers == [.cursor, .codex])
        #expect(result.items.contains { $0.kind == .rule && $0.name == "ts" })
    }

    @Test func copyMCPAndRuleIntoProjectForClaude() throws {
        let (home, project) = try makeSandbox()
        let backups = BackupService(root: home.appending(path: "backups"))
        let global = Scanner.scan(scope: .global, rules: rules, installed: allTools, home: home)
        let server = try #require(global.items.first { $0.kind == .mcp })
        let target = CopyTarget(scope: .project(project.path), tool: .claudeCode)

        let plan = CopyPlanner.plan(item: server, target: target, rules: rules, home: home)
        #expect(plan.status == .new)
        #expect(plan.destinationURL?.lastPathComponent == ".mcp.json")
        try CopyPlanner.apply(plan, resolution: .overwrite, backups: backups)

        // Copying the same server again is reported as identical.
        let again = CopyPlanner.plan(item: server, target: target, rules: rules, home: home)
        #expect(again.status == .identical)

        let local = Scanner.scan(scope: .project(project.path), rules: rules, installed: allTools, home: home)
        let rule = try #require(local.items.first { $0.kind == .rule })
        let rulePlan = CopyPlanner.plan(item: rule, target: target, rules: rules, home: home)
        #expect(rulePlan.destinationURL?.path.hasSuffix(".claude/rules/ts.md") == true)
        try CopyPlanner.apply(rulePlan, resolution: .overwrite, backups: backups)
        let written = try String(contentsOf: project.appending(path: ".claude/rules/ts.md"), encoding: .utf8)
        #expect(written.hasPrefix("---\npaths:\n  - \"*.ts\""))
    }

    @Test func conflictCreatesBackup() throws {
        let (home, project) = try makeSandbox()
        let backups = BackupService(root: home.appending(path: "backups"))
        try "old".write(to: project.appending(path: "CLAUDE.md"), atomically: true, encoding: .utf8)
        let local = Scanner.scan(scope: .project(project.path), rules: rules, installed: allTools, home: home)
        let agents = try #require(local.items.first { $0.name == "AGENTS.md" })
        let plan = CopyPlanner.plan(item: agents, target: CopyTarget(scope: .project(project.path), tool: .claudeCode),
                                    rules: rules, home: home)
        #expect(plan.status == .conflict)
        let outcome = try CopyPlanner.apply(plan, resolution: .append, backups: backups)
        guard case .written(let backup?) = outcome else {
            Issue.record("missing backup")
            return
        }
        #expect(try String(contentsOf: backup, encoding: .utf8) == "old")
        #expect(try String(contentsOf: project.appending(path: "CLAUDE.md"), encoding: .utf8) == "old\n\n# Project")
    }
}
