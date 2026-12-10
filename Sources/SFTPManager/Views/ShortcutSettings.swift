import SwiftUI
import AppKit

/// Lists every shortcut; clicking one records a new key for it.
struct ShortcutSettings: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var recorder = ShortcutRecorder()
    /// Why the last attempt was refused, and for which action.
    @State private var refusal: (action: ShortcutAction, message: String)?

    var body: some View {
        Form {
            Section {
                Text(L.shortcutHint)
                    .font(Style.callout)
                    .foregroundStyle(.secondary)
            }
            section(L.settingsGeneral, [.newConnection, .help])
            section(L.transfers, [.upload, .download])
            section(L.menuGo, [.refreshActive, .refreshBoth, .localParent, .remoteParent])
            section(L.menuView, [.sidebar, .transferList, .terminal])

            Section(L.shortcutFixed) {
                fixed(L.shortcutSettings, "⌘,")
                fixed(L.shortcutOpenSelection, "↩")
                fixed(L.shortcutDeleteSelection, "⌫")
            }

            Section {
                Button(L.shortcutResetAll) {
                    recorder.stop()
                    refusal = nil
                    model.shortcuts = ShortcutMap()
                }
                .disabled(model.shortcuts.isStandard)
            }
        }
        .formStyle(.grouped)
        .onDisappear { recorder.stop() }
    }

    private func section(_ title: String, _ actions: [ShortcutAction]) -> some View {
        Section(title) {
            ForEach(actions) { row($0) }
        }
    }

    private func row(_ action: ShortcutAction) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            LabeledContent(action.title) {
                HStack(spacing: 6) {
                    if model.shortcuts.isChanged(action) {
                        Button { assign(action.standard, to: action) } label: {
                            Image(systemName: "arrow.uturn.backward")
                        }
                        .buttonStyle(.borderless)
                        .help(L.shortcutReset)
                        .accessibilityLabel(L.shortcutReset)
                    }
                    ShortcutField(label: model.shortcuts[action]?.label,
                                  isRecording: recorder.action == action) { record(action) }
                }
            }
            if let refusal, refusal.action == action {
                Text(refusal.message)
                    .font(Style.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private func fixed(_ title: String, _ keys: String) -> some View {
        LabeledContent(title) {
            Text(keys).foregroundStyle(.secondary).frame(minWidth: ShortcutField.width)
        }
    }

    private func record(_ action: ShortcutAction) {
        refusal = nil
        recorder.start(action) { outcome in
            switch outcome {
            case .combo(let combo): assign(combo, to: action)
            case .clear: model.shortcuts[action] = nil
            case .unusable: refusal = (action, L.shortcutUnusable)
            }
        }
    }

    private func assign(_ combo: KeyCombo, to action: ShortcutAction) {
        if let problem = model.shortcuts.problem(with: combo, for: action) {
            refusal = (action, problem.message)
        } else {
            refusal = nil
            model.shortcuts[action] = combo
        }
    }
}

private struct ShortcutField: View {
    static let width: CGFloat = 96

    let label: String?
    let isRecording: Bool
    let start: () -> Void

    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: start) {
            Text(isRecording ? L.shortcutPressKeys : label ?? L.shortcutNone)
                .font(Style.callout)
                .foregroundStyle(isRecording || label == nil ? .secondary : .primary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .frame(minWidth: Self.width)
                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(accent.line(scheme).opacity(isRecording ? 1 : 0), lineWidth: 1.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Catches the next key press, before the menus see it — otherwise pressing a
/// shortcut that is in use would run it instead of recording it.
@MainActor
final class ShortcutRecorder: ObservableObject {
    enum Outcome: Equatable { case combo(KeyCombo), clear, unusable }

    @Published private(set) var action: ShortcutAction?
    private var monitor: Any?
    private var resignObserver: NSObjectProtocol?

    func start(_ action: ShortcutAction, then finish: @escaping (Outcome) -> Void) {
        stop()
        self.action = action
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] event in
            let isConsumed = MainActor.assumeIsolated {
                guard let self, self.action != nil else { return false }
                self.stop()
                // A click elsewhere gives up and still does what it was for.
                guard event.type == .keyDown else { return false }
                if let outcome = Self.outcome(of: event) { finish(outcome) }
                return true
            }
            return isConsumed ? nil : event
        }
        // Another window must not have its typing swallowed.
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.stop() } }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        monitor = nil
        resignObserver = nil
        if action != nil { action = nil }
    }

    /// Nil for Escape: leave everything as it was.
    static func outcome(of event: NSEvent) -> Outcome? {
        let bare = event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
        if bare, event.keyCode == 53 { return nil }
        if bare, event.keyCode == 51 { return .clear }
        return KeyCombo(event: event).map(Outcome.combo) ?? .unusable
    }
}
