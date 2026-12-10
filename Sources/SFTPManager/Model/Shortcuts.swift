import SwiftUI
import AppKit

/// A key with its modifiers, as a menu item takes it.
struct KeyCombo: Hashable, Sendable {
    /// Lowercase for letters. Arrows and the like are the characters AppKit uses
    /// for them, which are also `KeyEquivalent`'s.
    let key: Character
    let modifiers: Set<Modifier>

    /// In the order macOS writes them.
    enum Modifier: Character, CaseIterable, Sendable {
        case control = "^", option = "~", shift = "$", command = "@"

        var symbol: String {
            switch self {
            case .control: return "⌃"
            case .option: return "⌥"
            case .shift: return "⇧"
            case .command: return "⌘"
            }
        }
        var event: EventModifiers {
            switch self {
            case .control: return .control
            case .option: return .option
            case .shift: return .shift
            case .command: return .command
            }
        }
        var flag: NSEvent.ModifierFlags {
            switch self {
            case .control: return .control
            case .option: return .option
            case .shift: return .shift
            case .command: return .command
            }
        }
    }

    static let up: Character = "\u{F700}"
    static let down: Character = "\u{F701}"
    static let left: Character = "\u{F702}"
    static let right: Character = "\u{F703}"
    static let delete: Character = "\u{8}"
    static let `return`: Character = "\r"

    private static let named: [Character: String] = [
        up: "↑", down: "↓", left: "←", right: "→", delete: "⌫", `return`: "↩",
    ]
    /// By key code: these keys' characters vary with the modifiers held.
    private static let byKeyCode: [UInt16: Character] = [
        126: up, 125: down, 123: left, 124: right, 51: delete, 36: `return`,
    ]

    init(_ key: Character, _ modifiers: Set<Modifier> = [.command]) {
        self.key = key
        self.modifiers = modifiers
    }

    /// Nil for a key that cannot be a menu shortcut.
    init?(event: NSEvent) {
        var modifiers = Set(Modifier.allCases.filter { event.modifierFlags.contains($0.flag) })
        if let special = Self.byKeyCode[event.keyCode] {
            self.init(special, modifiers)
            return
        }
        // Asked for with ⌘ held, because that is when a Korean layout hands out
        // Latin letters — the ones a menu shortcut is matched against.
        guard let typed = event.characters(byApplyingModifiers: .command)?.lowercased(),
              typed.count == 1, var key = typed.first, Self.isPrintable(key) else { return nil }
        // Written ⌘? everywhere on the Mac, not ⇧⌘/.
        if key == "/", modifiers.contains(.shift) {
            key = "?"
            modifiers.remove(.shift)
        }
        self.init(key, modifiers)
    }

    /// The modifiers' symbols followed by the key, e.g. `$@r`.
    init?(stored: String) {
        var rest = Substring(stored)
        var modifiers: Set<Modifier> = []
        while rest.count > 1, let modifier = rest.first.flatMap(Modifier.init(rawValue:)) {
            modifiers.insert(modifier)
            rest = rest.dropFirst()
        }
        guard rest.count == 1, let key = rest.first,
              Self.named[key] != nil || Self.isPrintable(key) else { return nil }
        self.init(key, modifiers)
    }

    var stored: String {
        String(Modifier.allCases.filter(modifiers.contains).map(\.rawValue)) + String(key)
    }

    var label: String {
        Modifier.allCases.filter(modifiers.contains).map(\.symbol).joined()
            + (Self.named[key] ?? String(key).uppercased())
    }

    var keyboardShortcut: KeyboardShortcut {
        KeyboardShortcut(KeyEquivalent(key), modifiers: modifiers.reduce(into: []) { $0.insert($1.event) })
    }

    private static func isPrintable(_ key: Character) -> Bool {
        key.asciiValue.map { $0 > 0x20 && $0 < 0x7F } ?? false
    }
}

/// Everything with a shortcut that Settings can change.
enum ShortcutAction: String, CaseIterable, Identifiable, Sendable {
    case newConnection, help
    case upload, download
    case refreshActive, refreshBoth, localParent, remoteParent
    case sidebar, transferList, terminal

    var id: String { rawValue }

    var standard: KeyCombo {
        switch self {
        case .newConnection: return KeyCombo("n")
        case .help: return KeyCombo("?")
        case .upload: return KeyCombo(KeyCombo.right)
        case .download: return KeyCombo(KeyCombo.left)
        case .refreshActive: return KeyCombo("r")
        case .refreshBoth: return KeyCombo("r", [.command, .shift])
        case .localParent: return KeyCombo(KeyCombo.up)
        case .remoteParent: return KeyCombo(KeyCombo.up, [.command, .shift])
        case .sidebar: return KeyCombo("s", [.command, .control])
        case .transferList: return KeyCombo("t", [.command, .option])
        case .terminal: return KeyCombo("s", [.command, .option])
        }
    }

    var title: String {
        switch self {
        case .newConnection: return L.shortcutNewConnection
        case .help: return L.shortcutHelp
        case .upload: return L.upload
        case .download: return L.download
        case .refreshActive: return L.shortcutRefreshActive
        case .refreshBoth: return L.shortcutRefreshBoth
        case .localParent: return L.shortcutLocalParent
        case .remoteParent: return L.shortcutRemoteParent
        case .sidebar: return L.shortcutSidebar
        case .transferList: return L.shortcutTransferList
        case .terminal: return L.shortcutTerminal
        }
    }
}

/// The shortcuts in force: the defaults, with the user's changes on top.
struct ShortcutMap: Equatable, Sendable {
    /// Only what differs from the default. An inner nil is a shortcut the user
    /// removed.
    private var changes: [ShortcutAction: KeyCombo?] = [:]

    init() {}

    subscript(action: ShortcutAction) -> KeyCombo? {
        get { changes[action] ?? action.standard }
        set {
            if newValue == action.standard {
                changes.removeValue(forKey: action)
            } else {
                changes.updateValue(newValue, forKey: action)
            }
        }
    }

    var isStandard: Bool { changes.isEmpty }
    func isChanged(_ action: ShortcutAction) -> Bool { changes[action] != nil }

    // MARK: Checking

    enum Problem: Equatable {
        case needsCommand, reserved, taken(ShortcutAction)

        var message: String {
            switch self {
            case .needsCommand: return L.shortcutNeedsCommand
            case .reserved: return L.shortcutReserved
            case .taken(let action): return L.shortcutTaken(action.title)
            }
        }
    }

    /// What macOS and the standard menus already answer to.
    private static let reserved: Set<KeyCombo> = [
        KeyCombo("q"), KeyCombo("w"), KeyCombo("h"), KeyCombo("m"), KeyCombo(","), KeyCombo("."),
        KeyCombo("c"), KeyCombo("v"), KeyCombo("x"), KeyCombo("a"), KeyCombo("z"), KeyCombo("`"),
        KeyCombo("z", [.command, .shift]), KeyCombo("`", [.command, .shift]),
        KeyCombo("q", [.command, .shift]), KeyCombo("q", [.command, .control]),
        KeyCombo("q", [.command, .option]),
        KeyCombo("w", [.command, .shift]), KeyCombo("w", [.command, .option]),
        KeyCombo("h", [.command, .option]), KeyCombo("m", [.command, .option]),
        KeyCombo("d", [.command, .option]), KeyCombo("f", [.command, .control]),
        KeyCombo("3", [.command, .shift]), KeyCombo("4", [.command, .shift]),
        KeyCombo("5", [.command, .shift]),
    ]

    /// Why `combo` cannot be given to `action`, or nil if it can.
    func problem(with combo: KeyCombo, for action: ShortcutAction) -> Problem? {
        // Without ⌘ it would be typing: into a path, a filter or the shell.
        guard combo.modifiers.contains(.command) else { return .needsCommand }
        if Self.reserved.contains(combo) { return .reserved }
        return ShortcutAction.allCases.first { $0 != action && self[$0] == combo }.map(Problem.taken)
    }

    // MARK: Storage

    /// An empty string stands for a removed shortcut.
    var stored: [String: String] {
        Dictionary(uniqueKeysWithValues: changes.map { ($0.key.rawValue, $0.value?.stored ?? "") })
    }

    /// Anything unreadable or not allowed falls back to that action's default.
    init(stored: [String: String]) {
        for (name, text) in stored {
            guard let action = ShortcutAction(rawValue: name) else { continue }
            if text.isEmpty {
                self[action] = nil
            } else if let combo = KeyCombo(stored: text), combo.modifiers.contains(.command),
                      !Self.reserved.contains(combo) {
                self[action] = combo
            }
        }
    }
}

/// The map in force, for text that is built outside a view (the Help book,
/// tooltips). Lock-guarded like `Lang` and `Fonts`; views are redrawn by
/// `AppModel.shortcuts` changing.
enum Shortcuts {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var stored = ShortcutMap()

    static var current: ShortcutMap {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }

    static func label(_ action: ShortcutAction) -> String? { current[action]?.label }

    /// " (⌘R)" for the end of a tooltip, or nothing.
    static func suffix(_ action: ShortcutAction) -> String { label(action).map { " (\($0))" } ?? "" }
}
