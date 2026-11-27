import AgentDeckKit
import AppKit
import SwiftUI

/// Starts an agent in a Terminal session. The agent is independent of where it's saved:
/// you choose at launch the tool (any installed CLI) and the folder (any project or folder).
struct RunAgentSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let item: ConfigItem

    private enum Folder: Hashable {
        case scope(Scope)
        case custom(URL)
    }

    @State private var tool: ToolID = .claudeCode
    @State private var folder: Folder = .scope(.global)
    @State private var customFolder: URL?
    @State private var task = ""

    private var agent: AgentDefinition {
        AgentDefinition(name: item.name, text: item.text ?? "")
    }

    /// Every tool whose command-line interface is installed.
    private var runnableTools: [ToolID] {
        AgentLauncher.supportedTools.filter { AgentLauncher.executable(for: $0, home: model.home) != nil }
    }

    private var folderOptions: [Folder] {
        var options = model.projects.map { Folder.scope($0.scope) } + [.scope(.global)]
        if let customFolder { options.append(.custom(customFolder)) }
        return options
    }

    private func directory(_ folder: Folder) -> URL {
        switch folder {
        case .scope(let scope): scope.projectPath.map { URL(fileURLWithPath: $0) } ?? model.home
        case .custom(let url): url
        }
    }

    private func title(_ folder: Folder) -> String {
        switch folder {
        case .scope(let scope): scope.isGlobal ? tr("Home folder") : model.title(for: scope)
        case .custom(let url): model.abbreviate(url.path)
        }
    }

    private var command: String? {
        guard let executable = AgentLauncher.executable(for: tool, home: model.home) else { return nil }
        return AgentLauncher.command(tool: tool, executable: executable, agent: agent, task: task, directory: directory(folder))
    }

    private var toolDetail: String {
        switch tool {
        case .claudeCode:
            tr("The session runs as this agent, with its tools and model.")
        default:
            tr("{1} has no agent option: the session starts with the agent's instructions and your task. Tool and model limits from the agent file don't apply.", tool.displayName)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(LinearGradient(colors: [Semantic.success.opacity(0.8), Semantic.success],
                                                             startPoint: .top, endPoint: .bottom)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Run “{1}”", item.name)).font(.title3.weight(.bold))
                    Text(item.summary ?? tr("No description"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            if runnableTools.isEmpty {
                CheckRow(title: tr("No command-line tool available"),
                         detail: tr("Running agents needs the command-line tool of Claude Code (claude), Cursor (cursor-agent) or Codex (codex)."),
                         status: .warning)
                    .card()
            } else {
                Text(tr("The agent is passed at launch: it works with any tool and in any folder, even where it isn't installed."))
                    .font(.callout)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 0) {
                    CheckRow(title: tr("With"), detail: toolDetail) {
                        ToolChooser(selection: $tool, tools: runnableTools)
                    }
                    Divider().padding(.leading, 18)
                    CheckRow(title: tr("In"), detail: directory(folder).path) {
                        HStack(spacing: 8) {
                            Picker("", selection: $folder) {
                                ForEach(folderOptions, id: \.self) { option in
                                    Text(title(option)).tag(option)
                                }
                            }
                            .labelsHidden()
                            .fixedSize()
                            Button(tr("Other folder…"), action: chooseFolder)
                                .buttonStyle(.soft)
                        }
                    }
                }
                .padding(.vertical, 6)
                .card()

                VStack(alignment: .leading, spacing: 6) {
                    SectionTitle(text: tr("Task (optional)"))
                    TextEditor(text: $task)
                        .font(.callout)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(height: 90)
                        .card(cornerRadius: 10)
                        .overlay(alignment: .topLeading) {
                            if task.isEmpty {
                                Text(tr("e.g. format the files changed today"))
                                    .foregroundStyle(.tertiary)
                                    .padding(14)
                                    .allowsHitTesting(false)
                            }
                        }
                }

                if let command {
                    DisclosureGroup {
                        Text(command)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .lineLimit(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.05)))
                    } label: {
                        HStack {
                            Text(tr("Command")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(command, forType: .string)
                                model.showToast(tr("Command copied"))
                            } label: {
                                Label(tr("Copy command"), systemImage: "doc.on.doc")
                            }
                            .buttonStyle(.soft(.secondary))
                        }
                    }
                }
            }

            HStack {
                Label(tr("Opens in Terminal: you can follow the agent and keep talking to it."), systemImage: "terminal")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(tr("Cancel")) { dismiss() }
                    .buttonStyle(.soft(.secondary))
                    .keyboardShortcut(.cancelAction)
                Button {
                    run()
                } label: {
                    Label(tr("Run"), systemImage: "play.fill")
                }
                .buttonStyle(.gradient([Semantic.success, Color(hex: 0x1FA7BC)]))
                .keyboardShortcut(.defaultAction)
                .disabled(command == nil)
            }
        }
        .padding(22)
        .frame(width: 660)
        .background(AppBackground())
        .onAppear(perform: setDefaults)
    }

    /// Defaults: the tool that owns the agent if it can run it, and the agent's project (or the first project).
    private func setDefaults() {
        if runnableTools.contains(item.location.owner) {
            tool = item.location.owner
        } else if let first = runnableTools.first {
            tool = first
        }
        if case .project = item.location.scope {
            folder = .scope(item.location.scope)
        } else if let first = model.projects.first {
            folder = .scope(first.scope)
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = tr("Choose")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        customFolder = url
        folder = .custom(url)
    }

    private func run() {
        guard let command else { return }
        do {
            let script = try AgentLauncher.scriptFile(command: command, title: item.name)
            if let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
                NSWorkspace.shared.open([script], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
            } else {
                NSWorkspace.shared.open(script)
            }
            model.showToast(tr("{1} started in Terminal", item.name))
            dismiss()
        } catch {
            model.showToast(tr("Error: {1}", error.localizedDescription), isError: true)
        }
    }
}
