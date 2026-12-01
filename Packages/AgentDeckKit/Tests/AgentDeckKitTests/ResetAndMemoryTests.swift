import Foundation
import Testing
@testable import AgentDeckKit

@Suite("Factory reset, backups and memory")
struct ResetAndMemoryTests {
    let rules = Catalog.effectiveRules(state: AppState())
    let tools = Set(ToolID.allCases)

    /// Fake home: Claude skills (also read by Cursor), MCP in ~/.claude.json with other fields,
    /// an MCP server in Cursor and a built-in Cursor skill.
    func makeHome() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appending(path: "agentdeck-reset-\(UUID().uuidString)")
        let fm = FileManager.default
        try fm.createDirectory(at: home.appending(path: ".claude/skills/deploy"), withIntermediateDirectories: true)
        try fm.createDirectory(at: home.appending(path: ".cursor/skills-cursor/builtin"), withIntermediateDirectories: true)
        try "---\nname: deploy\n---\nx".write(to: home.appending(path: ".claude/skills/deploy/SKILL.md"), atomically: true, encoding: .utf8)
        try "---\nname: builtin\n---\nx".write(to: home.appending(path: ".cursor/skills-cursor/builtin/SKILL.md"), atomically: true, encoding: .utf8)
        try #"{"numStartups":3,"mcpServers":{"a":{"command":"x"},"b":{"command":"y"}},"oauthAccount":{"id":1}}"#
            .write(to: home.appending(path: ".claude.json"), atomically: true, encoding: .utf8)
        try #"{"mcpServers":{"pw":{"command":"npx"}}}"#.write(to: home.appending(path: ".cursor/mcp.json"), atomically: true, encoding: .utf8)
        return home
    }

    @Test func resetCursorKeepsClaudeSkillsAndBuiltIns() throws {
        let home = try makeHome()
        let global = Scanner.scan(scope: .global, rules: rules, installed: tools, home: home)
        let plan = Remover.resetPlan(tool: .cursor, results: [global], kinds: Set(ItemKind.allCases))
        // Cursor owns only its MCP server; it sees the Claude skill via compatibility, so it stays.
        #expect(plan.removals.map(\.item.name) == ["pw"])
        #expect(plan.kept.map(\.name) == ["deploy"])
    }

    @Test func resetClaudeRemovesMCPButKeepsOtherFieldsAndCanBeRestored() throws {
        let home = try makeHome()
        let backups = BackupService(root: home.appending(path: "backups"))
        let global = Scanner.scan(scope: .global, rules: rules, installed: tools, home: home)
        let plan = Remover.resetPlan(tool: .claudeCode, results: [global], kinds: [.mcp, .skill])
        #expect(Set(plan.removals.map(\.item.name)) == ["a", "b", "deploy"])
        // The skill is also read by Cursor: it must be reported.
        #expect(plan.removals.first { $0.item.name == "deploy" }?.alsoAffects == [.cursor])

        var session = backups.startSession(label: "Reset Claude Code")
        try Remover.remove(plan.removals.map(\.item), session: &session)

        let json = try JSONValue.parse(Data(contentsOf: home.appending(path: ".claude.json")))
        #expect(json["mcpServers"]?.objectValue?.isEmpty == true)
        #expect(json["numStartups"] == .number("3"))
        #expect(json["oauthAccount"]?["id"] == .number("1"))
        #expect(!FileManager.default.fileExists(atPath: home.appending(path: ".claude/skills/deploy").path))

        // The session backup puts everything back as it was.
        let record = try #require(backups.records().first { $0.label == "Reset Claude Code" })
        #expect(record.isRestorable)
        try backups.restore(record)
        let restored = try JSONValue.parse(Data(contentsOf: home.appending(path: ".claude.json")))
        #expect(restored["mcpServers"]?.objectValue?.keys == ["a", "b"])
        #expect(FileManager.default.fileExists(atPath: home.appending(path: ".claude/skills/deploy/SKILL.md").path))
    }

    @Test func memorySlugMatchesClaudeCode() {
        #expect(ClaudeMemory.slug(for: "/Users/brokenice/Francesco") == "-Users-brokenice-Francesco")
        #expect(ClaudeMemory.slug(for: "/Users/a/my.app_v2") == "-Users-a-my-app-v2")
    }

    @Test func memoryListAndDeleteUpdatesIndex() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: "agentdeck-mem-\(UUID().uuidString)")
        let memory = home.appending(path: ".claude/projects/-work-app/memory")
        try FileManager.default.createDirectory(at: memory, withIntermediateDirectories: true)
        try "---\nname: stack\ndescription: Uses Swift 6\nmetadata:\n  type: project\n---\nDetails"
            .write(to: memory.appending(path: "stack.md"), atomically: true, encoding: .utf8)
        // Real Claude Code format: node_type before type, quoted description.
        try "---\nname: tone\ndescription: \"Short answers\"\nmetadata:\n  node_type: memory\n  type: feedback\n---\n"
            .write(to: memory.appending(path: "tone.md"), atomically: true, encoding: .utf8)
        try "- [Stack](stack.md) — Swift 6\n- [Tone](tone.md) — short"
            .write(to: memory.appending(path: "MEMORY.md"), atomically: true, encoding: .utf8)

        let folders = ClaudeMemory.folders(home: home, projectPaths: ["/work/app"])
        let folder = try #require(folders.first)
        #expect(folder.projectPath == "/work/app")
        #expect(folder.entries.map(\.name) == ["stack", "tone"])
        #expect(folder.entries.first?.type == "project")
        #expect(folder.entries.first?.summary == "Uses Swift 6")
        #expect(folder.entries.last?.type == "feedback")
        #expect(folder.entries.last?.summary == "Short answers")

        var session = BackupService(root: home.appending(path: "backups")).startSession(label: "Memory")
        try ClaudeMemory.delete(folder.entries[0], session: &session)
        let index = try String(contentsOf: memory.appending(path: "MEMORY.md"), encoding: .utf8)
        #expect(index == "- [Tone](tone.md) — short")
        #expect(session.manifest.entries.count == 2)
    }
}
