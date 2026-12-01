import Foundation
import Testing
@testable import AgentDeckKit

@Suite("Running agents")
struct AgentLauncherTests {
    let claude = URL(fileURLWithPath: "/Users/me/.local/bin/claude")
    let project = URL(fileURLWithPath: "/Users/me/My Project")
    let formatter = AgentDefinition(name: "formatter", text: """
    ---
    name: formatter
    description: Formats the code of the project
    tools: Read, Edit, Bash
    model: haiku
    ---
    Format every changed file with the project's formatter.
    """)

    @Test func parsesDefinition() {
        #expect(formatter.description == "Formats the code of the project")
        #expect(formatter.tools == ["Read", "Edit", "Bash"])
        #expect(formatter.model == "haiku")
        #expect(formatter.prompt == "Format every changed file with the project's formatter.")
    }

    @Test func claudeGetsTheDefinitionInline() throws {
        let command = try #require(AgentLauncher.command(tool: .claudeCode, executable: claude, agent: formatter,
                                                         task: "format src", directory: project))
        #expect(command.hasPrefix("cd '/Users/me/My Project' && '/Users/me/.local/bin/claude' --agents '"))
        #expect(command.hasSuffix("--agent 'formatter' 'format src'"))
        // The JSON carries prompt, tools and model, so the agent doesn't need to be installed.
        let json = AgentLauncher.claudeAgentsJSON(formatter)
        let value = try JSONValue.parse(json)
        #expect(value["formatter"]?["tools"] == .array([.string("Read"), .string("Edit"), .string("Bash")]))
        #expect(value["formatter"]?["model"] == .string("haiku"))
    }

    @Test func quotesAreEscaped() {
        #expect(AgentLauncher.shellQuote("it's") == "'it'\\''s'")
        let command = AgentLauncher.command(tool: .claudeCode, executable: claude, agent: formatter, task: "don't; rm -rf /", directory: project)
        #expect(command?.hasSuffix("'don'\\''t; rm -rf /'") == true)
    }

    @Test func cursorAndCodexGetInstructionsAsFirstMessage() throws {
        let cursor = URL(fileURLWithPath: "/Users/me/.local/bin/cursor-agent")
        let command = try #require(AgentLauncher.command(tool: .cursor, executable: cursor, agent: formatter,
                                                         task: "format src", directory: project))
        #expect(command.contains("Format every changed file"))
        #expect(command.contains("Task: format src"))
        let codex = URL(fileURLWithPath: "/opt/homebrew/bin/codex")
        #expect(AgentLauncher.command(tool: .codex, executable: codex, agent: formatter, task: "", directory: project)?
            .contains("Ask me what to do.") == true)
        #expect(AgentLauncher.command(tool: .claudeDesktop, executable: codex, agent: formatter, task: "", directory: project) == nil)
    }

    @Test func scriptIsExecutable() throws {
        let url = try AgentLauncher.scriptFile(command: "echo hi", title: "formatter")
        #expect(url.pathExtension == "command")
        #expect(FileManager.default.isExecutableFile(atPath: url.path))
        try? FileManager.default.removeItem(at: url)
    }
}
