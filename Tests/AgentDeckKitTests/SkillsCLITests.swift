import Foundation
import Testing
@testable import AgentDeckKit

@Suite("Skills CLI and .agents links")
struct SkillsCLITests {
    private func makeHome() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appending(path: "agentdeck-skills-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        return home.resolvingSymlinksInPath()
    }

    private func addSkill(_ name: String, in folder: URL, description: String = "Does things") throws {
        let url = folder.appending(path: name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try "---\nname: \(name)\ndescription: \(description)\n---\nBody".write(
            to: url.appending(path: "SKILL.md"), atomically: true, encoding: .utf8)
    }

    @Test func readsTheGlobalLockFile() throws {
        let home = try makeHome()
        try FileManager.default.createDirectory(at: home.appending(path: ".agents"), withIntermediateDirectories: true)
        try """
        {"version":3,"skills":{"find-skills":{"source":"vercel-labs/skills","sourceType":"github",
        "sourceUrl":"https://github.com/vercel-labs/skills.git","commit":"abc","skillPath":"skills/find-skills/SKILL.md",
        "installedAt":"2026-11-30T08:00:38.473Z","updatedAt":"2026-11-30T08:00:38.473Z"}},"dismissed":{}}
        """.write(to: SkillsCLI.lockURL(for: .global, home: home), atomically: true, encoding: .utf8)

        let lock = SkillsCLI.readLock(SkillsCLI.lockURL(for: .global, home: home))
        let entry = try #require(lock["find-skills"])
        #expect(entry.source == "vercel-labs/skills")
        #expect(entry.sourceURL == "https://github.com/vercel-labs/skills.git")
        #expect(entry.commit == "abc")
        #expect(entry.installedAt != nil)
        #expect(SkillsCLI.readLock(home.appending(path: "missing.json")).isEmpty)
    }

    @Test func inventoryMarksTrackedAndManualSkills() throws {
        let home = try makeHome()
        let folder = SkillsCLI.skillsFolder(for: .global, home: home)
        try addSkill("tracked", in: folder, description: "From the CLI")
        try addSkill("manual", in: folder)
        try FileManager.default.createDirectory(at: folder.appending(path: "not-a-skill"), withIntermediateDirectories: true)
        try #"{"version":3,"skills":{"tracked":{"source":"me/repo"}}}"#
            .write(to: SkillsCLI.lockURL(for: .global, home: home), atomically: true, encoding: .utf8)

        let entries = SkillsCLI.inventory(scope: .global, home: home)
        #expect(entries.map(\.name) == ["manual", "tracked"])
        #expect(entries[0].lock == nil)
        #expect(entries[1].lock?.source == "me/repo")
        #expect(entries[1].description == "From the CLI")
        #expect(entries.allSatisfy { $0.claudeLink == .missing })
    }

    @Test func syncCreatesRelativeLinksAndSkipsConflicts() throws {
        let home = try makeHome()
        let project = home.appending(path: "project")
        let scope = Scope.project(project.path)
        let source = SkillsCLI.skillsFolder(for: scope, home: home)
        let destination = SkillsCLI.claudeFolder(for: scope, home: home)
        try addSkill("alpha", in: source)
        try addSkill("beta", in: source)
        try addSkill("beta", in: destination, description: "Claude's own copy")

        let result = try AgentsLinker.sync(source: source, destination: destination)
        #expect(result.created == ["alpha"])
        #expect(result.conflicts == ["beta"])

        let raw = try FileManager.default.destinationOfSymbolicLink(atPath: destination.appending(path: "alpha").path)
        #expect(raw == "../../.agents/skills/alpha")
        #expect(FileManager.default.fileExists(atPath: destination.appending(path: "alpha/SKILL.md").path))

        let states = SkillsCLI.inventory(scope: scope, home: home).map(\.claudeLink)
        #expect(states == [.linked, .conflict])

        // Running again changes nothing.
        #expect(try AgentsLinker.sync(source: source, destination: destination) == .init(conflicts: ["beta"]))
    }

    @Test func syncRemovesLinksOfDeletedSkills() throws {
        let home = try makeHome()
        let source = SkillsCLI.skillsFolder(for: .global, home: home)
        let destination = SkillsCLI.claudeFolder(for: .global, home: home)
        try addSkill("gone", in: source)
        try AgentsLinker.sync(source: source, destination: destination)
        try FileManager.default.removeItem(at: source.appending(path: "gone"))

        let result = try AgentsLinker.sync(source: source, destination: destination)
        #expect(result.removed == ["gone"])
        #expect(AgentsLinker.linkTarget(destination.appending(path: "gone")) == nil)
    }

    @Test func unlinkAllRemovesOnlyLinksIntoTheSharedFolderAndBacksThemUp() throws {
        let home = try makeHome()
        let source = SkillsCLI.skillsFolder(for: .global, home: home)
        let destination = SkillsCLI.claudeFolder(for: .global, home: home)
        try addSkill("shared", in: source)
        try addSkill("own", in: destination)
        try AgentsLinker.sync(source: source, destination: destination)

        let backups = BackupService(root: home.appending(path: "Backups"))
        var session = backups.startSession(label: "test")
        let removed = try AgentsLinker.unlinkAll(source: source, destination: destination, session: &session)
        #expect(removed == ["shared"])
        #expect(FileManager.default.fileExists(atPath: destination.appending(path: "own/SKILL.md").path))
        #expect(FileManager.default.fileExists(atPath: source.appending(path: "shared/SKILL.md").path))

        // Restoring the backup brings the link back (as a link, not a copy of the skill).
        let record = try #require(backups.records().first)
        try backups.restore(record)
        #expect(AgentsLinker.pointsInto(destination.appending(path: "shared"), source: source))
    }

    @Test func commandsUseTheScope() {
        let npx = SkillsCLI.Installation(npx: URL(fileURLWithPath: "/n/bin/npx"))
        #expect(SkillsCLI.command(.update, scope: .global, installation: npx)
                == "export PATH='/n/bin':$PATH && npx skills update -g")
        #expect(SkillsCLI.command(.add(source: "owner/repo"), scope: .project("/p x"), installation: npx)
                == "cd '/p x' && export PATH='/n/bin':$PATH && npx skills add 'owner/repo'")
        #expect(SkillsCLI.command(.remove(name: "a"), scope: .global, installation: nil) == "npx skills remove 'a' -g")
    }

    @Test func relativePaths() {
        #expect(AgentsLinker.relativePath(from: URL(fileURLWithPath: "/h/.claude/skills"),
                                          to: URL(fileURLWithPath: "/h/.agents/skills/x")) == "../../.agents/skills/x")
    }
}
