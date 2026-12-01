import Foundation
import Testing
@testable import AgentDeckKit

@Suite("Marketplace and creation")
struct MarketplaceTests {
    @Test func parsesGitHubReferences() {
        #expect(GitHubRef.parse("anthropics/skills") == GitHubRef(owner: "anthropics", repo: "skills"))
        #expect(GitHubRef.parse("https://github.com/anthropics/skills.git") == GitHubRef(owner: "anthropics", repo: "skills"))
        let folder = GitHubRef.parse("https://github.com/anthropics/skills/tree/main/skills/pdf")
        #expect(folder == GitHubRef(owner: "anthropics", repo: "skills", branch: "main", path: "skills/pdf"))
        #expect(GitHubRef.parse("not a repo") == nil)
    }

    @Test func registryPackageBecomesNpxConfig() throws {
        let json = """
        {"servers":[{"server":{"name":"com.example/files-mcp","description":"Files","version":"0.1.5",
          "packages":[{"registryType":"npm","identifier":"files-mcp","version":"0.1.5",
            "runtimeArguments":[{"type":"positional","value":"-y"}],
            "environmentVariables":[{"name":"API_KEY","isSecret":true},{"name":"MODE","default":"ro"}]}]},
          "_meta":{}}],"metadata":{"nextCursor":"abc"}}
        """
        let page = try MCPRegistry.parse(Data(json.utf8))
        #expect(page.next == "abc")
        let server = try #require(page.servers.first)
        let config = server.configuration()
        #expect(config["command"] == .string("npx"))
        #expect(config["args"] == .array([.string("-y"), .string("files-mcp@0.1.5")]))
        #expect(config["env"]?["API_KEY"] == .string("${API_KEY}"))
        #expect(config["env"]?["MODE"] == .string("ro"))
    }

    @Test func registryRemoteBecomesHTTPConfig() throws {
        let json = """
        {"servers":[{"server":{"name":"com.example/remote","remotes":[{"type":"streamable-http",
          "url":"https://x.dev/mcp","headers":[{"name":"Authorization","isRequired":true}]}]}}],"metadata":{}}
        """
        let server = try #require(try MCPRegistry.parse(Data(json.utf8)).servers.first)
        let config = server.configuration()
        #expect(config["type"] == .string("http"))
        #expect(config["headers"]?["Authorization"] == .string("Bearer ${AUTHORIZATION}"))
    }

    @Test func newMCPForCursorUsesCursorSyntax() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: "agentdeck-new-\(UUID().uuidString)")
        let config = Creator.mcpConfig(remote: false, command: "npx", arguments: "-y my-server",
                                       environment: "TOKEN=${TOKEN}", url: "", headers: "")
        #expect(config["args"] == .array([.string("-y"), .string("my-server")]))
        let item = Creator.mcpItem(name: "mine", config: config)
        let rules = Catalog.effectiveRules(state: AppState())
        let plan = CopyPlanner.plan(item: item, target: CopyTarget(scope: .global, tool: .cursor), rules: rules, home: home)
        #expect(plan.status == .new)
        guard case .mcpJSON(_, _, let written)? = plan.payload else {
            Issue.record("expected a JSON payload")
            return
        }
        #expect(written["env"]?["TOKEN"] == .string("${env:TOKEN}"))
    }

    @Test func newSkillAndRuleInstallIntoProject() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "agentdeck-new-\(UUID().uuidString)")
        let home = root.appending(path: "home")
        let project = root.appending(path: "project")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        let rules = Catalog.effectiveRules(state: AppState())
        let backups = BackupService(root: root.appending(path: "backups"))

        let folder = try Creator.makeSkillFolder(name: "release-notes", description: "Writes release notes", body: "Steps")
        let skill = try #require(Creator.skillItem(folder: folder))
        let skillPlan = CopyPlanner.plan(item: skill, target: CopyTarget(scope: .project(project.path), tool: .claudeCode),
                                         rules: rules, home: home)
        try CopyPlanner.apply(skillPlan, resolution: .overwrite, backups: backups)
        #expect(FileManager.default.fileExists(atPath: project.appending(path: ".claude/skills/release-notes/SKILL.md").path))

        let rule = Creator.textItem(kind: .rule, name: "typescript",
                                    text: Creator.ruleText(paths: ["**/*.ts"], body: "Use strict."))
        let rulePlan = CopyPlanner.plan(item: rule, target: CopyTarget(scope: .project(project.path), tool: .cursor),
                                        rules: rules, home: home)
        try CopyPlanner.apply(rulePlan, resolution: .overwrite, backups: backups)
        let cursorRule = try String(contentsOf: project.appending(path: ".cursor/rules/typescript.mdc"), encoding: .utf8)
        #expect(cursorRule.contains("globs: **/*.ts"))
        #expect(cursorRule.contains("alwaysApply: false"))
    }

    @Test func slugs() {
        #expect(Creator.slug("Release Notes!") == "release-notes")
        #expect(Creator.slug("  API  helper ") == "api-helper")
    }

    @Test func claudeConnectorsSearchIncludesSpark() {
        let spark = ClaudeConnectorsCatalog.matching("spark")
        #expect(spark.contains { $0.id == "claude.spark" })
        #expect(spark.first?.kind == .desktopExtension)
    }

    @Test func readRuleAppliesToSelectedProjectsOnly() {
        let root = FileManager.default.temporaryDirectory.appending(path: "agentdeck-proj-\(UUID().uuidString)").path
        let other = FileManager.default.temporaryDirectory.appending(path: "agentdeck-proj-\(UUID().uuidString)").path
        let rule = ReadRule(
            tool: .cursor, kind: .skill, scope: .project, path: ".claude/skills", format: .skillsDirectory,
            origin: .custom, isCopyTarget: false, projectPaths: [root]
        )
        #expect(rule.applies(to: .project(root)))
        #expect(!rule.applies(to: .project(other)))
        #expect(!rule.applies(to: .global))
    }

    @Test func mcpbSubstitutesDirectory() throws {
        let root = URL(fileURLWithPath: "/tmp/spark-ext")
        let config = MCPBInstaller.substituteDirectory(JSONObject([
            .init(key: "command", value: .string("node")),
            .init(key: "args", value: .array([.string("${__dirname}/server/index.js")])),
        ]), root: root)
        #expect(config["args"] == .array([.string("/tmp/spark-ext/server/index.js")]))
    }
}
