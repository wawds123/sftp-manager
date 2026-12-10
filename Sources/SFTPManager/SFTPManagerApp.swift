import SwiftUI
import AppKit

struct SFTPManagerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup("SFTP Manager") {
            ContentView()
                .environmentObject(model)
                .environment(\.appAccent, model.accent)
                .frame(minWidth: 1020, minHeight: 620)
                // Strings come from `L` and fonts from `Style`, neither of
                // which is observable, so the whole tree is rebuilt when either
                // changes.
                .id(model.uiIdentity)
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(L.menuAbout) { openWindow(id: "about") }
            }
            CommandGroup(replacing: .newItem) {
                Button(L.menuNewConnection) { model.newConnection() }
                    .keyboardShortcut(model.shortcuts[.newConnection]?.keyboardShortcut)
            }
            CommandMenu(L.menuGo) {
                Button(L.menuLocalParent) { model.goUp(.local) }
                    .keyboardShortcut(model.shortcuts[.localParent]?.keyboardShortcut)
                Button(L.menuRemoteParent) { model.goUp(.remote) }
                    .keyboardShortcut(model.shortcuts[.remoteParent]?.keyboardShortcut)
                Divider()
                // Refresh follows the pane the user last clicked into; the title
                // names it so the menu says which one will reload.
                Button(L.menuRefreshActive(model.activePane.title)) { model.refreshActivePane() }
                    .keyboardShortcut(model.shortcuts[.refreshActive]?.keyboardShortcut)
                Button(L.menuRefreshBoth) { model.refreshBothPanes() }
                    .keyboardShortcut(model.shortcuts[.refreshBoth]?.keyboardShortcut)
            }
            CommandMenu(L.transfers) {
                Button(L.upload) { model.startTransfer(direction: .upload, items: model.local.selectedItems) }
                    .keyboardShortcut(model.shortcuts[.upload]?.keyboardShortcut)
                    .disabled(model.local.selection.isEmpty)
                Button(L.download) { model.startTransfer(direction: .download, items: model.remote.selectedItems) }
                    .keyboardShortcut(model.shortcuts[.download]?.keyboardShortcut)
                    .disabled(model.remote.selection.isEmpty)
                Divider()
                Picker(L.doubleClickLabel, selection: $model.localDoubleClickAction) {
                    ForEach(LocalDoubleClickAction.allCases) { action in
                        Text(action.label).tag(action)
                    }
                }
            }
            CommandMenu(L.menuView) {
                Button(model.sidebarCollapsed ? L.expandSidebar : L.collapseSidebar) {
                    withAnimation(.snappy(duration: 0.2)) { model.sidebarCollapsed.toggle() }
                }
                .keyboardShortcut(model.shortcuts[.sidebar]?.keyboardShortcut)
                Divider()
                Button(L.transferList) {
                    if model.showBottomPanel && model.bottomTab == .transfers {
                        model.showBottomPanel = false
                    } else {
                        model.showBottomPanel = true
                        model.bottomTab = .transfers
                    }
                }
                .keyboardShortcut(model.shortcuts[.transferList]?.keyboardShortcut)
                Button(L.terminal) { model.toggleTerminal() }
                    .keyboardShortcut(model.shortcuts[.terminal]?.keyboardShortcut)
                    .disabled(!model.status.isConnected)
            }
            CommandGroup(replacing: .help) {
                Button(L.menuHelp) { openWindow(id: "help") }
                    .keyboardShortcut(model.shortcuts[.help]?.keyboardShortcut)
            }
        }

        Window(L.menuHelp, id: "help") {
            HelpView()
                .environmentObject(model)
                .environment(\.appAccent, model.accent)
                .id(model.uiIdentity)
        }
        .defaultSize(width: 820, height: 580)

        Window(L.menuAbout, id: "about") {
            AboutView()
                .frame(width: 420)
                .id(model.uiIdentity)
        }
        // A fixed-size panel: the content sizes itself, so no resize handles.
        .windowResizability(.contentSize)

        // Adds the standard Settings item and ⌘, to the app menu.
        Settings {
            SettingsView()
                .environmentObject(model)
                .environment(\.appAccent, model.accent)
                .id(model.language)
        }
    }
}

/// SwiftPM-built apps do not get an activation policy for free; without this the
/// window can launch behind whatever was frontmost.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// The Help and About windows must not keep the app alive on their own, but
    /// closing the last file-browser window should still quit.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
