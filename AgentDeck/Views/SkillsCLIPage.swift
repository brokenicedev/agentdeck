import AgentDeckKit
import AppKit
import SwiftUI

/// The `skills` CLI (skills.sh) and the shared `.agents/skills` folders: which skills are there, where they
/// come from, which tools read them, and whether Claude Code reads them too (through links).
struct SkillsCLIPage: View {
    @Environment(AppModel.self) private var model
    @State private var installing = false
    @State private var preview: PreviewContent?

    var body: some View {
        Page(description: tr("The skills CLI (npx skills, skills.sh) installs skills into the shared .agents/skills folder. Cursor and Codex read it by themselves; Claude Code reads it only if you turn it on here.")) {
            HStack {
                Spacer()
                Button {
                    installing = true
                } label: {
                    Label(tr("Install Skills…"), systemImage: "plus")
                }
                .buttonStyle(.gradient)
                .controlSize(.large)
                RoundIconButton(systemImage: "arrow.clockwise", help: tr("Refresh (⌘R)"),
                                spinning: !model.scanning.isEmpty) {
                    model.rescanAll()
                }
            }
        } content: {
            CLICard()
            ReadersCard()
            if model.agentsScopes.isEmpty {
                VStack(spacing: 10) {
                    IconTile(systemImage: "shippingbox.circle.fill", color: Self.color, size: 44)
                    Text(tr("No .agents/skills folder yet")).font(.headline)
                    Text(tr("Install a skill with the CLI to create one, globally or in a project."))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .card()
            }
            ForEach(model.agentsScopes, id: \.self) { scope in
                ScopeSection(scope: scope, preview: $preview)
            }
        }
        .pageHeader(tr("Skills CLI"))
        .sheet(isPresented: $installing) { InstallSkillsSheet() }
        .previewSheet($preview)
    }

    static let color = Color(hex: 0x10B981)
}

/// Is the CLI there, and how is it run.
private struct CLICard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let cli = model.skillsCLI
        SectionCard(tr("Command-line tool")) {
            if let cli {
                CheckRow(title: "skills" + (cli.version.map { " \($0)" } ?? ""), detail: detail(cli),
                         status: cli.canRun ? .ok : .warning) {
                    HStack(spacing: 8) {
                        Button(tr("List")) { model.runSkillsCLI(.list, scope: .global) }
                            .buttonStyle(.soft(.secondary))
                        Button(tr("Check for Updates")) { model.runSkillsCLI(.check, scope: .global) }
                            .buttonStyle(.soft)
                    }
                    .disabled(!cli.canRun)
                }
            } else {
                CheckRow(title: tr("Never run on this Mac"),
                         detail: tr("It needs Node.js: AgentDeck runs it with npx skills. Your .agents/skills folders are shown anyway."),
                         status: .neutral)
            }
        }
    }

    private func detail(_ cli: SkillsCLI.Installation) -> String {
        if let executable = cli.executable {
            return tr("Installed globally · {1}", model.abbreviate(executable.path))
        }
        if cli.npx != nil {
            return tr("Run with npx (found in npx's cache). Commands open in Terminal.")
        }
        return tr("npx not found: install Node.js to run it.")
    }
}

/// Which tools read the shared folder.
private struct ReadersCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SectionCard(tr("Who reads .agents/skills")) {
            row(.cursor, tr("Always: it's one of Cursor's own skills folders (the CLI doesn't load ~/.agents/skills yet, a known Cursor bug)."))
            Divider().padding(.leading, 16)
            row(.codex, tr("Always: it's where Codex looks for skills."))
            Divider().padding(.leading, 16)
            row(.claudeCode, tr("Only where you turn it on, below: AgentDeck links each skill into .claude/skills and keeps the links up to date at every refresh."))
        }
    }

    private func row(_ tool: ToolID, _ detail: String) -> some View {
        HStack(spacing: 12) {
            ToolGlyph(tool: tool, size: 26)
                .saturation(model.installed.contains(tool) ? 1 : 0)
            VStack(alignment: .leading, spacing: 2) {
                Text(tool.displayName + (model.installed.contains(tool) ? "" : tr(" · not installed")))
                    .font(.callout.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if tool == .claudeCode {
                let on = model.agentsScopes.filter(model.claudeReadsAgents).count
                Chip(text: tr("{1} of {2} folders", String(on), String(model.agentsScopes.count)),
                     color: on > 0 ? Theme.color(tool) : .secondary)
            } else {
                Chip(text: tr("native"), color: Theme.color(tool))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

/// The shared folder of a scope (global or a project).
private struct ScopeSection: View {
    @Environment(AppModel.self) private var model
    let scope: Scope
    @Binding var preview: PreviewContent?

    var body: some View {
        let entries = model.agentsInventories[scope] ?? []
        let claudeOn = model.claudeReadsAgents(scope)
        let folder = SkillsCLI.skillsFolder(for: scope, home: model.home)
        SectionCard(model.title(for: scope) + " · " + (scope.isGlobal ? "~/.agents/skills" : ".agents/skills")) {
            HStack(spacing: 10) {
                Toggle(isOn: Binding(get: { claudeOn }, set: { model.setClaudeReadsAgents(scope, $0) })) {
                    Text(tr("Claude Code reads it")).font(.caption)
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .disabled(!model.installed.contains(.claudeCode) || entries.isEmpty && !claudeOn)
                .help(tr("Links each skill of this folder into {1}", scope.isGlobal ? "~/.claude/skills" : ".claude/skills"))
                Menu {
                    Button(tr("Check for Updates")) { model.runSkillsCLI(.check, scope: scope) }
                    Button(tr("Update All")) { model.runSkillsCLI(.update, scope: scope) }
                    Divider()
                    Button(tr("Show in Finder")) { model.reveal(folder) }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 18)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(tr("More actions"))
            }
        } content: {
            if entries.isEmpty {
                Text(tr("No skills in this folder"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(16)
            } else {
                DividedForEach(entries) { entry in
                    EntryRow(entry: entry, scope: scope, claudeOn: claudeOn, preview: $preview)
                }
            }
        }
    }
}

private struct EntryRow: View {
    @Environment(AppModel.self) private var model
    let entry: SkillsCLI.Entry
    let scope: Scope
    let claudeOn: Bool
    @Binding var preview: PreviewContent?
    @State private var confirmRemove = false

    var body: some View {
        let item = model.item(for: entry)
        HStack(spacing: 12) {
            KindGlyph(kind: .skill, size: 28)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.name).font(.callout.weight(.semibold))
                    if let lock = entry.lock {
                        Badge(text: lock.source ?? tr("skills CLI"), color: SkillsCLIPage.color, systemImage: "shippingbox.fill")
                            .help(lockHelp(lock))
                    } else {
                        Badge(text: tr("added by hand"))
                            .help(tr("Not in the CLI's lock file: it can't be updated with the CLI."))
                    }
                    linkBadge
                }
                if let description = entry.description {
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 12)
            ReaderBadges(readers: readers)
            PreviewButton { preview = previewContent(item) }
            Menu {
                if let item {
                    Button(tr("Open Details")) { model.push(.item(item.id)) }
                }
                Button(tr("Show in Finder")) { model.reveal(entry.url) }
                if entry.lock != nil {
                    Divider()
                    Button(tr("Remove with the CLI…"), role: .destructive) { confirmRemove = true }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, model.density.rowPadding)
        .confirmationDialog(tr("Remove “{1}” with the skills CLI?", entry.name), isPresented: $confirmRemove) {
            Button(tr("Open in Terminal"), role: .destructive) {
                model.runSkillsCLI(.remove(name: entry.name), scope: scope)
            }
        } message: {
            Text(tr("The CLI removes it from .agents/skills, from the links it made and from its lock file. It asks for confirmation in Terminal."))
        }
    }

    /// Tools that see this skill: Cursor and Codex always (if installed), Claude Code through the link.
    private var readers: [ToolID] {
        var tools = [ToolID.cursor, .codex].filter(model.installed.contains)
        if entry.claudeLink == .linked { tools.insert(.claudeCode, at: 0) }
        return tools
    }

    @ViewBuilder
    private var linkBadge: some View {
        switch entry.claudeLink {
        case .linked:
            Badge(text: tr("linked for Claude"), color: Theme.color(.claudeCode), systemImage: "link")
        case .conflict where claudeOn:
            Badge(text: tr("name taken in .claude/skills"), color: Semantic.warning, systemImage: "exclamationmark.triangle.fill")
                .help(tr("Claude Code already has a skill with this name that isn't a link: AgentDeck leaves it alone."))
        case .missing where claudeOn:
            Badge(text: tr("not linked yet"), color: .secondary)
        default:
            EmptyView()
        }
    }

    private func lockHelp(_ lock: SkillsCLI.LockEntry) -> String {
        var lines = [lock.sourceURL ?? lock.source ?? ""]
        if let commit = lock.commit { lines.append(tr("Commit {1}", String(commit.prefix(10)))) }
        if let date = lock.updatedAt ?? lock.installedAt {
            lines.append(tr("Updated {1}", date.formatted(date: .abbreviated, time: .shortened)))
        }
        return lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private func previewContent(_ item: ConfigItem?) -> PreviewContent {
        if let item { return .item(item, model: model) }
        let file = entry.url.appending(path: "SKILL.md")
        return PreviewContent(
            title: entry.name, subtitle: model.abbreviate(entry.url.path), kind: .skill,
            text: (try? String(contentsOf: file, encoding: .utf8)) ?? "", fileURL: file,
            isEditable: true, isMarkdown: true
        )
    }
}

/// `skills add <source>` in Terminal, globally or in a project. The CLI asks which skills and agents.
private struct InstallSkillsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var source = ""
    @State private var scope: Scope = .global

    private var trimmed: String { source.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var command: String { SkillsCLI.command(.add(source: trimmed), scope: scope, installation: model.skillsCLI) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                IconTile(systemImage: "shippingbox.circle.fill", color: SkillsCLIPage.color, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Install Skills with the CLI")).font(.title3.weight(.bold))
                    Text(tr("Runs skills add in Terminal: it asks which skills to install and for which agents."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                CheckRow(title: tr("Source"), detail: tr("owner/repo, a GitHub URL, a git URL or a local folder")) {
                    TextField("vercel-labs/agent-skills", text: $source)
                        .textFieldStyle(.plain)
                        .glassField()
                        .frame(width: 280)
                }
                Divider().padding(.leading, 18)
                CheckRow(title: tr("Where"), detail: SkillsCLI.skillsFolder(for: scope, home: model.home).path) {
                    Picker("", selection: $scope) {
                        Text(tr("Global")).tag(Scope.global)
                        ForEach(model.projects) { project in
                            Text(project.name).tag(project.scope)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            .padding(.vertical, 6)
            .card()

            if !trimmed.isEmpty {
                Text(command)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.05)))
            }

            HStack {
                Label(tr("Refresh AgentDeck when the CLI is done."), systemImage: "terminal")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(tr("Cancel")) { dismiss() }
                    .buttonStyle(.soft(.secondary))
                    .keyboardShortcut(.cancelAction)
                Button {
                    model.runSkillsCLI(.add(source: trimmed), scope: scope)
                    dismiss()
                } label: {
                    Label(tr("Open in Terminal"), systemImage: "terminal")
                }
                .buttonStyle(.gradient)
                .keyboardShortcut(.defaultAction)
                .disabled(trimmed.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 620)
        .background(AppBackground())
    }
}
