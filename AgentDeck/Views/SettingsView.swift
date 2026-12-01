import AgentDeckKit
import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TabView {
            GeneralSettings()
                .tabItem { Label(tr("General"), systemImage: "gearshape") }
            AppearanceSettings()
                .tabItem { Label(tr("Appearance"), systemImage: "paintpalette") }
            BackupSettings()
                .tabItem { Label(tr("Backups"), systemImage: "clock.arrow.circlepath") }
        }
        .frame(width: 680, height: 560)
        // Rebuilds every label when the language changes.
        .id(model.language)
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @State private var token = ""
    @State private var newSource = ""

    var body: some View {
        @Bindable var model = model
        @Bindable var updater = AppUpdater.shared
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SectionCard(tr("General")) {
                    CheckRow(title: tr("Language"), detail: tr("Interface language")) {
                        SegmentedPills(selection: $model.language, options: AppLanguage.allCases, label: \.displayName)
                    }
                    Divider().padding(.leading, 18)
                    CheckRow(title: tr("Open files with"), detail: tr("Editor used by Open and Open in Editor")) {
                        Picker("", selection: $model.preferredEditor) {
                            Text(tr("System default")).tag("")
                            ForEach(model.installedEditors, id: \.id) { editor in
                                Text(editor.name).tag(editor.id)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    Divider().padding(.leading, 18)
                    CheckRow(title: tr("Menu bar"),
                             detail: tr("Icon at the top with tools, projects and quick actions; the app keeps running with the window closed, without the Dock icon")) {
                        Toggle("", isOn: $model.showMenuBar).toggleStyle(.switch).labelsHidden()
                    }
                }

                SectionCard(tr("Updates")) {
                    CheckRow(title: tr("Check automatically"),
                             detail: tr("Looks for a new version of AgentDeck once a day and asks before installing it")) {
                        Toggle("", isOn: $updater.automaticallyChecksForUpdates).toggleStyle(.switch).labelsHidden()
                    }
                    Divider().padding(.leading, 18)
                    CheckRow(title: tr("Version {1}", updater.currentVersion),
                             detail: tr("Check now for a new version")) {
                        Button(tr("Check for Updates…")) { updater.checkForUpdates() }
                            .disabled(!updater.canCheckForUpdates)
                    }
                }

                SectionCard(tr("Marketplace")) {
                    CheckRow(title: tr("Marketplace"),
                             detail: tr("Skills and MCP servers to install. Uses the network only while it's open.")) {
                        Toggle("", isOn: $model.marketplaceEnabled).toggleStyle(.switch).labelsHidden()
                    }
                    if model.marketplaceEnabled {
                        Divider().padding(.leading, 18)
                        CheckRow(title: tr("GitHub access"), detail: model.githubAccessDescription,
                                 status: GitHubAuth.token(allowGH: model.useGHToken) == nil ? .neutral : .ok)
                        Divider().padding(.leading, 18)
                        CheckRow(title: tr("Use the GitHub CLI login"),
                                 detail: tr("If gh is installed and logged in, its token is used when none is saved here")) {
                            Toggle("", isOn: $model.useGHToken).toggleStyle(.switch).labelsHidden()
                        }
                        Divider().padding(.leading, 18)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(tr("Personal access token")).font(.callout.weight(.semibold))
                            Text(tr("Optional. Raises GitHub's limit and allows private repositories. A read-only token is enough; it's stored in the Keychain."))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack {
                                SecureField("ghp_…", text: $token).glassField()
                                Button(tr("Save")) {
                                    if GitHubAuth.saveToken(token.trimmingCharacters(in: .whitespaces)) {
                                        token = ""
                                        model.resetGitHubClient()
                                        model.showToast(tr("Token saved in the Keychain"))
                                    }
                                }
                                .buttonStyle(.soft)
                                .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty)
                                if GitHubAuth.keychainToken() != nil {
                                    Button(tr("Remove")) {
                                        GitHubAuth.deleteToken()
                                        model.resetGitHubClient()
                                    }
                                    .buttonStyle(.soft(Semantic.danger))
                                }
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                    }
                }

                if model.marketplaceEnabled {
                    SectionCard(tr("Skill sources")) {
                        Button(tr("Clear cache")) { model.clearMarketplaceCache() }
                            .buttonStyle(.soft(.secondary))
                    } content: {
                        ForEach(model.skillSources) { source in
                            HStack {
                                Image(systemName: "shippingbox").foregroundStyle(.secondary)
                                Text(source.displayName).font(.callout.monospaced())
                                Spacer()
                                Button {
                                    model.removeSkillSource(source)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .help(tr("Remove"))
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                            Divider().padding(.leading, 18)
                        }
                        HStack {
                            TextField(tr("owner/repo or a github.com link"), text: $newSource)
                                .glassField()
                                .onSubmit(addSource)
                            Button(tr("Add"), action: addSource)
                                .buttonStyle(.soft)
                                .disabled(newSource.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                    }
                }
            }
            .padding(24)
        }
        .background(AppBackground())
    }

    private func addSource() {
        if model.addSkillSource(newSource) { newSource = "" }
    }
}

// MARK: - Appearance

private struct AppearanceSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: tr("Theme"))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 12)], spacing: 12) {
                        ForEach(ThemePreset.allCases) { preset in
                            ThemePreviewCard(preset: preset, isSelected: model.themePreset == preset)
                                .onTapGesture { model.themePreset = preset }
                        }
                    }
                }

                SectionCard(tr("Appearance")) {
                    settingRow(tr("Color scheme"), detail: model.themePreset.forcesDark ? tr("Midnight is always dark") : tr("Follows the Mac or stays fixed")) {
                        SegmentedPills(selection: $model.appearance, options: AppearanceScheme.allCases, label: \.displayName)
                        .disabled(model.themePreset.forcesDark)
                    }
                    Divider().padding(.leading, 18)
                    settingRow(tr("Density"), detail: tr("Spacing between list rows")) {
                        SegmentedPills(selection: $model.density, options: Density.allCases, label: \.displayName)
                    }
                    Divider().padding(.leading, 18)
                    settingRow(tr("Reduce transparency"), detail: tr("Solid cards and a plain background")) {
                        Toggle("", isOn: $model.reduceTransparency).toggleStyle(.switch).labelsHidden()
                    }
                    Divider().padding(.leading, 18)
                    settingRow(tr("Reduce motion"), detail: tr("No animations")) {
                        Toggle("", isOn: $model.reduceMotion).toggleStyle(.switch).labelsHidden()
                    }
                }
            }
            .padding(24)
        }
        .background(AppBackground())
    }

    private func settingRow<Control: View>(_ title: String, detail: String, @ViewBuilder control: () -> Control) -> some View {
        CheckRow(title: title, detail: detail) {
            control()
        }
    }
}

/// Theme preview: a mini window with background, sidebar and cards.
private struct ThemePreviewCard: View {
    let preset: ThemePreset
    let isSelected: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = preset.palette(dark: scheme == .dark)
        VStack(spacing: 7) {
            ZStack(alignment: .topLeading) {
                palette.base
                ForEach(Array(palette.blobs.enumerated()), id: \.offset) { _, blob in
                    RadialGradient(colors: [blob.color, blob.color.opacity(0)], center: blob.center,
                                   startRadius: 0, endRadius: 110 * blob.radius)
                }
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(palette.isDark ? Color.white.opacity(0.08) : Color.white.opacity(0.55))
                        .frame(width: 22)
                        .overlay(alignment: .top) {
                            RoundedRectangle(cornerRadius: 2).fill(palette.accent)
                                .frame(height: 6).padding(3).padding(.top, 8)
                        }
                    VStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 4).fill(palette.cardFill).frame(height: 18)
                        RoundedRectangle(cornerRadius: 4).fill(palette.cardFill)
                    }
                }
                .padding(6)
            }
            .frame(height: 74)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? palette.accent : Color.primary.opacity(0.1), lineWidth: isSelected ? 2.5 : 1)
            )
            Text(preset.displayName)
                .font(.callout.weight(isSelected ? .semibold : .regular))
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Backups

private struct BackupSettings: View {
    @Environment(AppModel.self) private var model
    @State private var restoring: BackupRecord?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(tr("Before every change, copy, deletion or factory reset, AgentDeck saves the touched files here. “Restore” puts them back (the current state is saved in turn)."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button(tr("Open Folder")) {
                        try? FileManager.default.createDirectory(at: model.backups.root, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(model.backups.root)
                    }
                    .buttonStyle(.soft)
                }

                SectionCard(tr("Backups · {1}", String(model.backupRecords.count))) {
                    if model.backupRecords.isEmpty {
                        CheckRow(title: tr("No backups"), detail: tr("They'll be created at the first change"), status: .neutral)
                    }
                    ForEach(Array(model.backupRecords.prefix(60).enumerated()), id: \.element.id) { index, record in
                        if index > 0 { Divider().padding(.leading, 18) }
                        CheckRow(
                            title: record.label,
                            detail: "\(record.date.formatted(date: .abbreviated, time: .shortened)) · "
                                + (record.manifest.map { files($0) } ?? tr("no file list")),
                            status: record.isRestorable ? .ok : .neutral
                        ) {
                            HStack(spacing: 8) {
                                Button {
                                    NSWorkspace.shared.open(record.folder)
                                } label: {
                                    Image(systemName: "folder")
                                }
                                .buttonStyle(.soft(.secondary))
                                .help(tr("Show files"))
                                Button(tr("Restore")) { restoring = record }
                                    .buttonStyle(.soft)
                                    .disabled(!record.isRestorable)
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
        .background(AppBackground())
        .onAppear { model.refreshBackups() }
        .confirmationDialog(tr("Restore “{1}”?", restoring?.label ?? ""),
                            isPresented: Binding(get: { restoring != nil }, set: { if !$0 { restoring = nil } }),
                            titleVisibility: .visible) {
            Button(tr("Restore")) {
                if let restoring { model.restore(restoring) }
                restoring = nil
            }
        } message: {
            Text(tr("Files will go back to how they were at that moment. The current state is saved in a new backup."))
        }
    }

    private func files(_ manifest: BackupManifest) -> String {
        let names = manifest.entries.map { URL(fileURLWithPath: $0.original).lastPathComponent }
        let shown = names.prefix(3).joined(separator: ", ")
        return names.count > 3 ? tr("{1} and {2} more", shown, String(names.count - 3)) : shown
    }
}
