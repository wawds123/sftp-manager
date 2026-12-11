import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    /// Width of the open sidebar; the folded rail has a fixed width.
    @State private var sidebarWidth: CGFloat = 220

    private static let sidebarRange: ClosedRange<CGFloat> = 190...320

    var body: some View {
        // Not a `NavigationSplitView`: on macOS 26 its sidebar is a glass panel
        // that runs up behind the window controls, and nothing lets it start
        // below the title bar. This one is a plain box under the toolbar.
        HStack(spacing: 0) {
            ConnectionSidebar()
                .frame(width: model.sidebarCollapsed ? ConnectionSidebar.railWidth : sidebarWidth)
                .background(Color.primary.opacity(0.035), in: sidebarShape)
                .overlay(sidebarShape.strokeBorder(Color.primary.opacity(0.09)))
                .clipShape(sidebarShape)
                .overlay(alignment: .trailing) { if !model.sidebarCollapsed { sidebarResizeEdge } }
                .padding(.leading, 8)
                .padding(.trailing, 6)
                .padding(.bottom, 8)

            GeometryReader { proxy in
                VStack(spacing: 0) {
                    FilePanes(width: proxy.size.width)

                    if model.showBottomPanel {
                        ResizableBottomPanel(available: proxy.size.height)
                    }
                }
            }
            // The same gaps the sidebar keeps from the window's edges.
            .padding(.trailing, 8)
            .padding(.bottom, 8)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .toolbar { toolbarContent }
        .background(SidebarFoldAccessory(model: model))
        .sheet(item: $model.editingConnection) { connection in
            ConnectionEditorView(connection: connection)
                .environmentObject(model)
        }
        .sheet(item: $model.promptRequest) { request in
            PromptSheet(request: request)
        }
        .sheet(item: $model.hostKeyRequest) { request in
            HostKeySheet(request: request)
        }
        .sheet(item: $model.conflictRequest) { request in
            ConflictSheet(request: request)
        }
        .alert(
            L.error,
            isPresented: Binding(
                get: { model.alertMessage != nil },
                set: { if !$0 { model.alertMessage = nil } }
            ),
            presenting: model.alertMessage
        ) { _ in
            Button(L.ok, role: .cancel) { model.alertMessage = nil }
        } message: { message in
            Text(message)
        }
    }

    private var sidebarShape: RoundedRectangle { RoundedRectangle(cornerRadius: 10) }

    /// A thin strip on the sidebar's right edge that drags its width.
    private var sidebarResizeEdge: some View {
        WidthHandle(currentWidth: { sidebarWidth }) { target in
            sidebarWidth = min(max(target, Self.sidebarRange.lowerBound), Self.sidebarRange.upperBound)
        }
        .frame(width: 6)
    }

    private var connectionStatusItem: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            ConnectionStatusLabel(status: model.status)
        }
    }


    /// macOS 26 wraps every toolbar item in a shared glass capsule. Each item
    /// here already has its own shape (or needs none), so the extra outline
    /// is only noise.
    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if #available(macOS 26, *) {
            connectionStatusItem.sharedBackgroundVisibility(.hidden)
            actionItems.sharedBackgroundVisibility(.hidden)
        } else {
            connectionStatusItem
            actionItems
        }
    }

    private var actionItems: some ToolbarContent {
        ToolbarItemGroup {
            if !model.edits.isEmpty {
                Menu {
                    ForEach(model.edits) { edit in
                        Menu(edit.name) {
                            Text(edit.remotePath)
                            Text(edit.status.label)
                            if edit.uploadCount > 0 {
                                Text(L.uploadCount(edit.uploadCount))
                            }
                            Divider()
                            Button(L.openInEditorApp) { model.openEditLocally(edit) }
                            Button(L.revealInFinder) { model.revealEditInFinder(edit) }
                            Button(L.uploadNow) { model.uploadEdit(edit.id) }
                            if case .failed = edit.status {
                                Button(L.resumeWatching) { model.resumeEditing(edit) }
                            }
                            Divider()
                            Button(L.stopEditing, role: .destructive) { model.stopEditing(edit) }
                        }
                    }
                    Divider()
                    Button(L.stopAllEditing, role: .destructive) { model.stopAllEditing() }
                } label: {
                    Label(L.editingCount(model.edits.count), systemImage: "square.and.pencil")
                }
                .help(L.editingHelp)
            }

            // A menu with a label of its own rather than a `.menu` picker: with
            // the toolbar's glass turned off, the popup's bezel hugged its
            // text on the left and could not be padded from outside.
            Menu {
                Picker(L.conflictPolicyLabel, selection: $model.conflictPolicy) {
                    ForEach(ConflictPolicy.allCases) { policy in
                        Text(policy.label).tag(policy)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                ConflictPolicyLabel(title: model.conflictPolicy.label)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(L.conflictPolicyHelp)

            Button {
                if model.showBottomPanel && model.bottomTab == .transfers {
                    model.showBottomPanel = false
                } else {
                    model.showBottomPanel = true
                    model.bottomTab = .transfers
                }
            } label: {
                Label(L.transfers, systemImage: model.activeTransferCount > 0 ? "arrow.up.arrow.down.circle.fill" : "arrow.up.arrow.down.circle")
            }
            .help(L.transfersHelp)

            Button {
                model.toggleTerminal()
            } label: {
                Label(L.terminal, systemImage: "terminal")
            }
            .disabled(!model.status.isConnected)
            .help(L.terminalHelp)

            if model.status.isConnected {
                Button {
                    model.disconnect()
                } label: {
                    Label(L.disconnect, systemImage: "bolt.slash")
                }
            }
        }
    }
}

/// The local and remote panes side by side, with a boundary that can be dragged.
///
/// Not an `HSplitView`: that always draws a line between the two, up behind the
/// title bar as well, and the active pane's outline already tells them apart.
private struct FilePanes: View {
    @EnvironmentObject private var model: AppModel
    let width: CGFloat

    /// The local pane's share, so both panes grow and shrink with the window.
    @State private var share: CGFloat = 0.5

    private static let minimum: CGFloat = 320

    private func clamped(_ local: CGFloat) -> CGFloat {
        max(0, min(max(local, Self.minimum), width - Self.minimum))
    }

    var body: some View {
        let local = clamped((width * share).rounded())
        HStack(spacing: 0) {
            FilePaneView(pane: model.local)
                .frame(width: local)
            FilePaneView(pane: model.remote)
                .frame(maxWidth: .infinity)
        }
        .overlay(alignment: .leading) {
            WidthHandle(currentWidth: { local }) { share = clamped($0) / max(width, 1) }
                .frame(width: 8)
                .offset(x: local - 4)
        }
    }
}

/// The toolbar's conflict-policy control: the current choice and an up/down
/// chevron inside a rounded box with room on both sides.
private struct ConflictPolicyLabel: View {
    let title: String

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .font(Style.callout)
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .frame(minWidth: 140, minHeight: 28)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))
        .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct ConnectionStatusLabel: View {
    let status: ConnectionStatus

    private var color: Color {
        switch status {
        case .connected: return .green
        case .connecting: return .orange
        case .failed, .lost: return .red
        case .disconnected: return .secondary
        }
    }

    private var text: String {
        switch status {
        case .disconnected: return L.notConnected
        case .connecting(let name): return L.connecting(name)
        case .connected(let name): return name
        case .failed: return L.connectionFailed
        case .lost: return L.connectionLost
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            if status.isBusy {
                ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 10, height: 10)
            } else {
                Circle().fill(color).frame(width: 8, height: 8)
            }
            Text(text)
                .font(Style.itemName)
                .lineLimit(1)
        }
    }
}


/// The transfer queue plus its drag handle.
///
/// The height lives here as `@State`, not on `AppModel`: writing the model on
/// every frame of a drag re-rendered `ContentView` — both file panes included —
/// which made the resize stutter. The model is updated once, when the drag ends.
private struct ResizableBottomPanel: View {
    @EnvironmentObject private var model: AppModel

    /// Height of the whole detail area, used to keep room for the file panes.
    let available: CGFloat

    @State private var draggedHeight: CGFloat?
    @State private var isHovering = false
    @State private var isDragging = false

    private var limit: ClosedRange<CGFloat> {
        let floor: CGFloat = model.bottomTab == .terminal ? 160 : 120
        return floor...max(floor, available - 220)
    }

    /// The dragged height, or a size that fits what the panel is showing.
    private var height: CGFloat {
        if let draggedHeight {
            return min(max(draggedHeight, limit.lowerBound), limit.upperBound)
        }
        // A shell needs room for a usable number of rows; the queue only needs
        // room for the transfers it actually has.
        let wanted: CGFloat
        if model.bottomTab == .terminal {
            wanted = 300
        } else {
            let rows = CGFloat(max(model.transfers.count, 1))
            wanted = BottomPanelView.headerHeight + rows * TransferQueueView.rowHeight
        }
        return min(max(wanted, limit.lowerBound), min(340, limit.upperBound))
    }

    var body: some View {
        VStack(spacing: 0) {
            handle
            BottomPanelView()
                .frame(height: height)
        }
        .onAppear { draggedHeight = model.transferPanelHeight }
    }

    private var handle: some View {
        ZStack {
            Divider()
            Capsule()
                .fill(Color.secondary.opacity(isHovering || isDragging ? 0.55 : 0.28))
                .frame(width: 36, height: 4)

            ResizeHandle(
                currentHeight: { height },
                onDrag: { target in
                    isDragging = true
                    draggedHeight = min(max(target, limit.lowerBound), limit.upperBound).rounded()
                },
                onDragEnded: {
                    isDragging = false
                    commit()
                },
                onReset: {
                    draggedHeight = nil
                    commit()
                },
                onHover: { isHovering = $0 }
            )
        }
        .frame(height: 11)
        .frame(maxWidth: .infinity)
        .help(L.resizeHandleHelp)
    }

    private func commit() {
        model.transferPanelHeight = draggedHeight
        model.persistPanelHeight()
    }
}
