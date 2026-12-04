import AgentDeckKit
import AppKit
import DeckDesign
import SwiftUI

@main
struct AgentDeckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        // Single window: reopening it from the menu bar brings it to the front instead of duplicating it.
        Window("AgentDeck", id: "main") {
            RootView()
                .environment(model)
                .frame(minWidth: 1040, minHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            AppCommands(model: model)
        }
        .commands {
            let _ = model.language
            DeckHelpCommands(appName: "AgentDeck", prepare: {
                model.guideTopic = model.currentGuideTopic
            })
        }

        Window(DeckGuide.menuTitle(appName: "AgentDeck"), id: DeckGuide.windowID) {
            GuideView()
                .environment(model)
                .deckGuideWindowFrame()
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: DeckGuide.defaultWidth, height: DeckGuide.defaultHeight)

        Settings {
            SettingsView()
                .environment(model)
        }

        MenuBarExtra(isInserted: Binding(get: { model.showMenuBar }, set: { model.showMenuBar = $0 })) {
            MenuBarPanel()
                .environment(model)
        } label: {
            Image("AppToolbarMark")
                .resizable()
                .renderingMode(.template)
                .frame(width: 18, height: 18)
        }
        .menuBarExtraStyle(.window)
    }
}

/// File and View menu items. Reading `model.language` refreshes them when the language changes.
struct AppCommands: Commands {
    let model: AppModel

    var body: some Commands {
        let _ = model.language
        CommandGroup(after: .appInfo) {
            Button(tr("Check for Updates…")) { AppUpdater.shared.checkForUpdates() }
                .disabled(!AppUpdater.shared.canCheckForUpdates)
        }
        CommandGroup(after: .newItem) {
            Button(tr("Add Project…")) { model.presentAddProject() }
                .keyboardShortcut("o")
        }
        CommandGroup(after: .toolbar) {
            Button(tr("Refresh")) { model.rescanAll() }
                .keyboardShortcut("r")
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var observers: [NSObjectProtocol] = []

    private var menuBarVisible: Bool {
        UserDefaults.standard.object(forKey: "menuBar.visible") as? Bool ?? true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        dismissStrayGuideWindows()
        // Starts Sparkle: scheduled update checks run from here.
        _ = AppUpdater.shared
        // Needed when the app is launched with `swift run`, without an .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        // Like Docker Desktop: with the menu bar icon on, the Dock icon is shown only while a window is open.
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
            guard let window = note.object as? NSWindow else { return }
            MainActor.assumeIsolated { AppDelegate.windowAppeared(window) }
        })
        observers.append(center.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { note in
            guard let window = note.object as? NSWindow else { return }
            MainActor.assumeIsolated { [weak self] in self?.windowWillClose(window) }
        })
        observers.append(center.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { [weak self] in self?.updateDockIcon(closing: nil) }
        })
    }

    private func dismissStrayGuideWindows() {
        for window in NSApp.windows where window.identifier?.rawValue == DeckGuide.windowID {
            window.orderOut(nil)
        }
    }

    /// With the menu bar icon, the app keeps running even after closing the window.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !menuBarVisible
    }

    /// Real app windows (main, help, settings), not the menu bar panel or other helper panels.
    private static func isAppWindow(_ window: NSWindow) -> Bool {
        window.styleMask.contains(.titled) && !(window is NSPanel) && window.canBecomeMain
    }

    private static func windowAppeared(_ window: NSWindow) {
        guard isAppWindow(window), NSApp.activationPolicy() != .regular else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func windowWillClose(_ window: NSWindow) {
        guard Self.isAppWindow(window) else { return }
        updateDockIcon(closing: window)
    }

    private func updateDockIcon(closing: NSWindow?) {
        let hasWindows = NSApp.windows.contains { $0 !== closing && $0.isVisible && Self.isAppWindow($0) }
        let wanted: NSApplication.ActivationPolicy = (menuBarVisible && !hasWindows) ? .accessory : .regular
        guard NSApp.activationPolicy() != wanted else { return }
        NSApp.setActivationPolicy(wanted)
    }
}