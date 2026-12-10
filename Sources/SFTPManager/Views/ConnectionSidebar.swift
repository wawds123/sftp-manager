import SwiftUI
import AppKit

/// The button that folds the server list to a rail and back.
///
/// It lives in the title bar, right after the close/minimise/zoom buttons, in
/// both states — installed as a title-bar accessory by `SidebarFoldAccessory`.
/// A toolbar item given to the sidebar column still landed in the main toolbar
/// on macOS 26, after the sidebar, and a button drawn by the sidebar could not
/// be placed in the title bar reliably.
struct SidebarFoldButton: View {
    @EnvironmentObject private var model: AppModel
    /// The window's theme, handed in. The title bar's own `colorScheme` can't be
    /// used: macOS 26 switches it on its own, and the icon then came out black
    /// on a dark title bar or white on a light one.
    let isDark: Bool

    var body: some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { model.sidebarCollapsed.toggle() }
        } label: {
            Image(systemName: "sidebar.left")
                .font(.system(size: 15))
                .foregroundStyle((isDark ? Color.white : .black).opacity(0.8))
                .frame(width: 30, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(model.sidebarCollapsed ? L.expandSidebar : L.collapseSidebar)
    }
}

/// Installs `SidebarFoldButton` beside the window controls once the view is in
/// a window.
struct SidebarFoldAccessory: NSViewRepresentable {
    let model: AppModel

    func makeNSView(context: Context) -> Probe { Probe(model: model) }
    func updateNSView(_ view: Probe, context: Context) {
        view.isDark = context.environment.colorScheme == .dark
        view.apply()
    }

    final class Probe: NSView {
        let model: AppModel
        var isDark = false

        init(model: AppModel) {
            self.model = model
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        /// Installs the button, or updates the one already there: this view is
        /// rebuilt with the rest of the window when the language changes, the
        /// title bar is not.
        func apply() {
            guard let window else { return }
            let button = AnyView(SidebarFoldButton(isDark: isDark).environmentObject(model))
            if let installed = window.titlebarAccessoryViewControllers.first(where: { $0.identifier == Self.id }) {
                (installed.view as? NSHostingView<AnyView>)?.rootView = button
                return
            }
            let host = NSHostingView(rootView: button)
            host.frame = NSRect(x: 0, y: 0, width: 38, height: 28)
            let accessory = NSTitlebarAccessoryViewController()
            accessory.identifier = Self.id
            accessory.view = host
            accessory.layoutAttribute = .leading
            window.addTitlebarAccessoryViewController(accessory)
        }

        static let id = NSUserInterfaceItemIdentifier("sidebar-fold")
    }
}

struct ConnectionSidebar: View {
    @EnvironmentObject private var model: AppModel

    /// Width of the folded sidebar: an icon and an initial per server.
    static let railWidth: CGFloat = 64

    @FocusState private var listFocused: Bool

    private var collapsed: Bool { model.sidebarCollapsed }

    var body: some View { content }

    private var content: some View {
        VStack(spacing: 0) {
            List(selection: $model.selectedConnectionID) {
                Section(collapsed ? "" : L.servers) {
                    ForEach(model.connections) { connection in
                        Group {
                            if collapsed {
                                CollapsedConnectionRow(
                                    connection: connection,
                                    isActive: model.activeConnectionID == connection.id
                                )
                            } else {
                                ConnectionRow(
                                    connection: connection,
                                    isActive: model.activeConnectionID == connection.id
                                )
                            }
                        }
                        .contentShape(Rectangle())
                        // A List row that carries its own tap gesture loses the
                        // built-in click-to-select, so selection is driven here.
                        .simultaneousGesture(TapGesture(count: 1).onEnded {
                            model.selectedConnectionID = connection.id
                            listFocused = true
                        })
                        .simultaneousGesture(TapGesture(count: 2).onEnded {
                            model.selectedConnectionID = connection.id
                            model.requestSession(for: connection.id)
                        })
                        .contextMenu {
                            if model.isConnected(to: connection.id) {
                                Button(L.disconnect) { model.disconnect() }
                            } else {
                                Button(L.connect) { model.requestSession(for: connection.id) }
                            }
                            Button(L.edit) { model.editingConnection = connection }
                            Divider()
                            Button(L.delete, role: .destructive) { model.deleteConnection(connection.id) }
                        }
                        .background(HideSystemSelection())
                        .tag(connection.id)
                        .listRowBackground(
                            Group {
                                if model.selectedConnectionID == connection.id {
                                    SelectedRowBackground(isFocused: listFocused, cornerRadius: 8)
                                } else {
                                    Color.clear
                                }
                            }
                            .padding(.horizontal, 10)
                        )
                    }
                }
            }
            .focused($listFocused)
            .listStyle(.sidebar)
            // The sidebar style lays its own translucent material, tinted by
            // whatever is behind the window, over the box ContentView draws;
            // the list and the footer then came out in two different colours.
            .scrollContentBackground(.hidden)
            .overlay {
                if model.connections.isEmpty && !collapsed {
                    ContentUnavailableView {
                        Label(L.noServers, systemImage: "server.rack")
                    } description: {
                        Text(L.noServersDetail)
                    }
                }
            }

            Divider()

            if collapsed {
                collapsedControls
            } else {
                expandedControls
            }
        }
    }

    /// The folded footer: add, remove, and connect or disconnect, stacked.
    private var collapsedControls: some View {
        VStack(spacing: 10) {
            Button { model.newConnection() } label: {
                Image(systemName: "plus")
            }
            .help(L.addServer)

            Button {
                if let id = model.selectedConnectionID { model.deleteConnection(id) }
            } label: {
                Image(systemName: "minus")
            }
            .disabled(model.selectedConnectionID == nil)
            .help(L.deleteServer)

            if model.isConnected(to: model.selectedConnectionID) {
                Button { model.disconnect() } label: {
                    Image(systemName: "bolt.slash")
                }
                .help(L.disconnect)
            } else {
                Button {
                    if let id = model.selectedConnectionID { model.requestSession(for: id) }
                } label: {
                    Image(systemName: "bolt.fill")
                }
                .disabled(model.selectedConnectionID == nil || model.status.isBusy)
                .help(L.connect)
            }
        }
        .buttonStyle(.borderless)
        .font(.system(size: 13))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }

    private var expandedControls: some View {
            HStack(spacing: 8) {
                Button { model.newConnection() } label: {
                    Image(systemName: "plus")
                }
                .help(L.addServer)

                Button { model.editSelectedConnection() } label: {
                    Image(systemName: "pencil")
                }
                .disabled(model.selectedConnectionID == nil)
                .help(L.editServer)

                Button {
                    if let id = model.selectedConnectionID { model.deleteConnection(id) }
                } label: {
                    Image(systemName: "minus")
                }
                .disabled(model.selectedConnectionID == nil)
                .help(L.deleteServer)

                Spacer()

                // The selected server is already the live one: offer the only
                // thing left to do with it rather than a second Connect.
                if model.isConnected(to: model.selectedConnectionID) {
                    Button {
                        model.disconnect()
                    } label: {
                        Label(L.disconnect, systemImage: "bolt.slash")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else {
                    Button {
                        if let id = model.selectedConnectionID { model.requestSession(for: id) }
                    } label: {
                        Label(L.connect, systemImage: "bolt.fill")
                    }
                    .buttonStyle(AccentButtonStyle())
                    .disabled(model.selectedConnectionID == nil || model.status.isBusy)
                }
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
    }
}

/// A server in the folded sidebar: its icon and the first letter of its
/// name. The full name and address are in the tooltip.
private struct CollapsedConnectionRow: View {
    let connection: Connection
    let isActive: Bool

    private var initial: String {
        connection.displayName.first.map { String($0).uppercased() } ?? "?"
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: isActive ? "bolt.horizontal.circle.fill" : "server.rack")
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(isActive ? Color.green : Color.secondary)
                .frame(width: 16)
            Text(initial)
                .font(Style.itemName)
                .foregroundStyle(Color.primary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .help("\(connection.displayName)\n\(connection.subtitle)")
    }
}

private struct ConnectionRow: View {
    let connection: Connection
    let isActive: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isActive ? "bolt.horizontal.circle.fill" : "server.rack")
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(isActive ? Color.green : Color.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(connection.displayName)
                    .font(Style.itemName)
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                Text(connection.subtitle)
                    .font(Style.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
    }
}
