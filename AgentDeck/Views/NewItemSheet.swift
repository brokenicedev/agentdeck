import AgentDeckKit
import AppKit
import SwiftUI

/// Fields of a new item. Also used to pre-fill an install from the marketplace.
struct NewItemDraft {
    var kind: ItemKind = .skill
    var name = ""
    var description = ""
    var body = ""
    // MCP
    var remote = false
    var command = ""
    var arguments = ""
    var environment = ""
    var url = ""
    var headers = ""
    // Rule
    var alwaysApply = true
    var globs = ""
    // Skill coming from a folder (chosen, downloaded from GitHub or from the marketplace)
    var skillFolder: URL?
    /// Where an installed item comes from (shown in the sheet).
    var origin: String?

    /// Pre-filled MCP server from the official registry.
    static func from(_ server: RegistryServer) -> NewItemDraft {
        var draft = NewItemDraft(kind: .mcp)
        draft.name = server.configName
        draft.origin = server.name
        applyMCPConfig(server.configuration(), to: &draft)
        return draft
    }

    static func from(_ entry: MarketplaceMCPServer, config: JSONObject? = nil) -> NewItemDraft {
        var draft = NewItemDraft(kind: .mcp)
        draft.name = entry.configName
        if let claude = entry.claude {
            draft.origin = tr("Claude Marketplace · {1}", claude.name)
        } else {
            draft.origin = entry.subtitle ?? entry.displayName
        }
        applyMCPConfig(config ?? entry.configuration(), to: &draft)
        return draft
    }

    /// MCP server declared by a Claude Code plugin.
    static func from(pluginServer name: String, config: JSONObject, origin: String) -> NewItemDraft {
        var draft = NewItemDraft(kind: .mcp)
        draft.name = name
        draft.origin = origin
        applyMCPConfig(config, to: &draft)
        return draft
    }

    private static func applyMCPConfig(_ config: JSONObject, to draft: inout NewItemDraft) {
        if let url = config["url"]?.stringValue {
            draft.remote = true
            draft.url = url
            draft.headers = (config["headers"]?.objectValue?.entries ?? []).map { "\($0.key): \($0.value.stringValue ?? "")" }.joined(separator: "\n")
        } else {
            draft.command = config["command"]?.stringValue ?? ""
            draft.arguments = (config["args"]?.arrayValue ?? []).compactMap(\.stringValue).joined(separator: "\n")
        }
        draft.environment = (config["env"]?.objectValue?.entries ?? []).map { "\($0.key)=\($0.value.stringValue ?? "")" }.joined(separator: "\n")
    }
}

struct NewItemRequest: Identifiable {
    let id = UUID()
    var draft: NewItemDraft
    var scope: Scope?
    /// The kind can't be changed (installs from the marketplace).
    var lockKind = false
}

struct NewItemSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var draft: NewItemDraft
    private let lockKind: Bool
    @State private var scopes: Set<Scope>
    @State private var tools: Set<ToolID> = []
    @State private var resolution: ConflictResolution = .skip
    @State private var skillSource: SkillSource = .write
    @State private var githubLink = ""
    @State private var fetching = false
    @State private var fetchError: String?
    @State private var preview: PreviewContent?
    @State private var workFolder = FileManager.default.temporaryDirectory.appending(path: "agentdeck-draft-\(UUID().uuidString)")

    private enum SkillSource: Hashable { case write, folder, github }

    private static let kinds: [ItemKind] = [.skill, .mcp, .rule, .agent, .command]

    init(request: NewItemRequest) {
        _draft = State(initialValue: request.draft)
        lockKind = request.lockKind
        _scopes = State(initialValue: request.scope.map { [$0] } ?? [])
        if request.draft.skillFolder != nil { _skillSource = State(initialValue: .folder) }
    }

    private var slug: String { Creator.slug(draft.name) }

    /// The virtual item to install, built from the current fields.
    private var item: ConfigItem? {
        switch draft.kind {
        case .mcp:
            guard !slug.isEmpty, draft.remote ? !draft.url.isEmpty : !draft.command.isEmpty else { return nil }
            let config = Creator.mcpConfig(remote: draft.remote, command: draft.command, arguments: draft.arguments,
                                           environment: draft.environment, url: draft.url, headers: draft.headers)
            return Creator.mcpItem(name: slug, config: config)
        case .skill:
            if skillSource != .write {
                return draft.skillFolder.flatMap(Creator.skillItem(folder:))
            }
            guard !slug.isEmpty else { return nil }
            let folder = workFolder.appending(path: slug)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let text = Creator.markdownWithFrontmatter(name: slug, description: draft.description, body: draft.body)
            try? text.write(to: folder.appending(path: "SKILL.md"), atomically: true, encoding: .utf8)
            return Creator.skillItem(folder: folder)
        case .rule:
            guard !slug.isEmpty else { return nil }
            let paths = draft.alwaysApply ? [] : draft.globs.split(whereSeparator: { $0 == "," || $0.isNewline })
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return Creator.textItem(kind: .rule, name: slug, text: Creator.ruleText(paths: paths, body: draft.body))
        case .agent, .command:
            guard !slug.isEmpty else { return nil }
            return Creator.textItem(kind: draft.kind, name: slug,
                                    text: Creator.markdownWithFrontmatter(name: slug, description: draft.description, body: draft.body))
        case .instruction:
            return nil
        }
    }

    private var plans: [CopyPlan] {
        guard let item else { return [] }
        return model.allScopes.filter(scopes.contains).flatMap { scope in
            model.targetTools(for: draft.kind).filter(tools.contains).map { tool in model.plan(item, to: CopyTarget(scope: scope, tool: tool)) }
        }
    }

    var body: some View {
        let plans = plans
        let actionable = plans.filter { $0.status == .new || ($0.status == .conflict && resolution != .skip) }

        VStack(alignment: .leading, spacing: 16) {
            header

            if !lockKind {
                SegmentedPills(selection: $draft.kind, options: Self.kinds, label: \.singular)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    form
                        .padding(16)
                        .card()
                    destinations
                    if !plans.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionTitle(text: tr("Preview"))
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                                    if index > 0 { Divider() }
                                    PlanRow(plan: plan, title: "\(model.title(for: plan.target.scope)) · \(plan.target.tool.displayName)")
                                }
                            }
                            .card()
                        }
                        if plans.contains(where: { $0.status == .conflict }) {
                            HStack {
                                Text(tr("If it already exists:"))
                                SegmentedPills(selection: $resolution, options: [.overwrite, .skip],
                                               label: { $0 == .overwrite ? tr("Overwrite") : tr("Skip") })
                            }
                            .font(.callout)
                        }
                    }
                }
            }

            HStack {
                Label(tr("A backup is saved before every change"), systemImage: "clock.arrow.circlepath")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(tr("Cancel")) { dismiss() }
                    .buttonStyle(.soft(.secondary))
                    .keyboardShortcut(.cancelAction)
                Button(actionable.count > 1 ? tr("Install ({1})", String(actionable.count)) : tr("Install")) {
                    model.apply(plans, resolution: resolution)
                    dismiss()
                }
                .buttonStyle(.gradient)
                .keyboardShortcut(.defaultAction)
                .disabled(actionable.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 760, height: 720)
        .background(AppBackground())
        .previewSheet($preview)
        .onAppear(perform: setDefaultTools)
        .onChange(of: draft.kind) { setDefaultTools() }
    }

    // MARK: Parts

    private var header: some View {
        HStack(spacing: 12) {
            KindGlyph(kind: draft.kind, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(lockKind ? tr("Install “{1}”", draft.name) : tr("New {1}", draft.kind.singular.lowercased()))
                    .font(.title3.weight(.bold))
                Text(draft.origin.map { tr("From {1}", $0) } ?? tr("Written in Claude Code format and converted for each tool you choose."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    @ViewBuilder
    private var form: some View {
        switch draft.kind {
        case .mcp: mcpForm
        case .skill: skillForm
        case .rule: ruleForm
        default: markdownForm(showDescription: true)
        }
    }

    private func field(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content()
        }
    }

    private func editor(_ text: Binding<String>, height: CGFloat, placeholder: String) -> some View {
        TextEditor(text: text)
            .font(.system(.callout, design: .monospaced))
            .scrollContentBackground(.hidden)
            .padding(6)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.04)))
            .overlay(alignment: .topLeading) {
                if text.wrappedValue.isEmpty {
                    Text(placeholder)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .padding(11)
                        .allowsHitTesting(false)
                }
            }
    }

    private var nameField: some View {
        field(tr("Name")) {
            TextField(tr("e.g. release-notes"), text: $draft.name)
                .glassField()
            if !draft.name.isEmpty, slug != draft.name {
                Text(tr("Saved as “{1}”", slug)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var mcpForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            nameField
            SegmentedPills(selection: $draft.remote, options: [false, true],
                           label: { $0 ? tr("Remote (HTTP)") : tr("Local (command)") })
            if draft.remote {
                field(tr("URL")) {
                    TextField("https://example.com/mcp", text: $draft.url).glassField()
                }
                field(tr("Headers (one per line, Name: value)")) {
                    editor($draft.headers, height: 60, placeholder: "Authorization: Bearer ${API_TOKEN}")
                }
            } else {
                field(tr("Command")) {
                    TextField("npx", text: $draft.command).glassField()
                }
                field(tr("Arguments (one per line)")) {
                    editor($draft.arguments, height: 60, placeholder: "-y\n@playwright/mcp@latest")
                }
                field(tr("Environment variables (one per line, NAME=value)")) {
                    editor($draft.environment, height: 60, placeholder: "API_KEY=${API_KEY}")
                }
            }
            Label(tr("Write tokens as ${NAME} instead of their value: they're converted to each tool's syntax and don't end up in project files."),
                  systemImage: "lock.shield")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var skillForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !lockKind {
                SegmentedPills(selection: $skillSource, options: [.write, .folder, .github],
                               label: { $0 == .write ? tr("Write") : $0 == .folder ? tr("From folder") : tr("From GitHub") })
            }
            switch skillSource {
            case .write:
                markdownForm(showDescription: true)
            case .folder, .github:
                if skillSource == .github && !lockKind {
                    HStack {
                        TextField("https://github.com/owner/repo/tree/main/skills/name", text: $githubLink)
                            .glassField()
                        Button(tr("Download")) { fetchFromGitHub() }
                            .buttonStyle(.soft)
                            .disabled(fetching || GitHubRef.parse(githubLink) == nil)
                    }
                } else if !lockKind {
                    Button {
                        chooseFolder()
                    } label: {
                        Label(tr("Choose a folder with SKILL.md…"), systemImage: "folder")
                    }
                    .buttonStyle(.soft)
                }
                if fetching { ProgressView().controlSize(.small) }
                if let fetchError {
                    Label(fetchError, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(Semantic.warning)
                }
                if let folder = draft.skillFolder, let item = Creator.skillItem(folder: folder) {
                    HStack(spacing: 10) {
                        KindGlyph(kind: .skill, size: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.callout.weight(.semibold))
                            Text(item.summary ?? tr("No description"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                            Text(trCount(fileCount(folder), one: "1 file", other: "{1} files"))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        PreviewButton {
                            preview = PreviewContent(title: item.name, subtitle: tr("Skill"), kind: .skill, text: item.text ?? "",
                                                     fileURL: nil, isEditable: false, isMarkdown: true)
                        }
                    }
                    Label(tr("Skills can contain scripts that the agent may run: check the content before installing."),
                          systemImage: "exclamationmark.shield")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var ruleForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            nameField
            SegmentedPills(selection: $draft.alwaysApply, options: [true, false],
                           label: { $0 ? tr("Always on") : tr("Only for some files") })
            if !draft.alwaysApply {
                field(tr("File patterns (comma or one per line)")) {
                    TextField("src/**/*.ts, *.tsx", text: $draft.globs).glassField()
                }
            }
            field(tr("Rule")) {
                editor($draft.body, height: 180, placeholder: tr("Write the rule in markdown…"))
            }
        }
    }

    private func markdownForm(showDescription: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            nameField
            if showDescription {
                field(tr("Description")) {
                    TextField(tr("When should the agent use it?"), text: $draft.description).glassField()
                }
            }
            field(tr("Content")) {
                editor($draft.body, height: 180, placeholder: tr("Write the instructions in markdown…"))
            }
        }
    }

    private var destinations: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: tr("Where"))
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(model.allScopes, id: \.self) { scope in
                            Toggle(isOn: Binding(get: { scopes.contains(scope) },
                                                 set: { if $0 { scopes.insert(scope) } else { scopes.remove(scope) } })) {
                                HStack(spacing: 6) {
                                    if let project = model.project(for: scope) {
                                        ProjectIcon(project: project, size: 16)
                                    } else {
                                        Image(systemName: "globe").foregroundStyle(Theme.accent)
                                    }
                                    Text(model.title(for: scope))
                                }
                            }
                            .toggleStyle(.checkbox)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }
                .frame(height: 120)
                .card()
            }
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: tr("For tools"))
                FlowLayout(spacing: 6) {
                    ForEach(model.targetTools(for: draft.kind)) { tool in
                        let selected = tools.contains(tool)
                        Button {
                            if selected { tools.remove(tool) } else { tools.insert(tool) }
                        } label: {
                            HStack(spacing: 5) {
                                ToolGlyph(tool: tool, size: 15)
                                Text(tool.displayName)
                                if selected { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
                            }
                            .font(.callout)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(selected ? Theme.accent.opacity(0.16) : Color.primary.opacity(0.05)))
                            .overlay(Capsule().strokeBorder(selected ? Theme.accent.opacity(0.6) : .clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text(tr("Each tool gets its own format and location; unsupported combinations are marked in the preview."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ClaudeDesktopSkillNote(kind: draft.kind)
            }
            .frame(width: 290)
        }
    }

    // MARK: Actions

    private func setDefaultTools() {
        // Claude Code by default; for MCP servers also the other tools that read MCP configs.
        let available = model.targetTools(for: draft.kind)
        tools.formIntersection(available)
        guard tools.isEmpty else { return }
        if available.contains(.claudeCode) { tools = [.claudeCode] } else if let first = available.first { tools = [first] }
    }

    private func fileCount(_ folder: URL) -> Int {
        let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        var count = 0
        while let url = enumerator?.nextObject() as? URL {
            if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true { count += 1 }
        }
        return count
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = tr("Choose")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if FileManager.default.fileExists(atPath: url.appending(path: "SKILL.md").path) {
            draft.skillFolder = url
            fetchError = nil
        } else {
            fetchError = tr("This folder has no SKILL.md")
        }
    }

    private func fetchFromGitHub() {
        guard let ref = GitHubRef.parse(githubLink) else { return }
        fetching = true
        fetchError = nil
        let client = model.github
        Task {
            do {
                draft.skillFolder = try await SkillCatalog.download(from: ref, client: client)
            } catch let limited as GitHubRateLimited {
                fetchError = GitHubMessages.rateLimited(limited.resetDate)
            } catch {
                fetchError = "\(error)"
            }
            fetching = false
        }
    }
}

enum GitHubMessages {
    static func rateLimited(_ reset: Date?) -> String {
        guard let reset else { return tr("GitHub is limiting requests: try again later or add a token in Settings › General.") }
        let time = reset.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Localization.locale))
        return tr("GitHub is limiting requests until {1}: try again later or add a token in Settings › General.", time)
    }
}
