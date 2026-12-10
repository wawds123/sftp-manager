import SwiftUI
import AppKit

/// What a list row is drawn on when it is selected.
///
/// A see-through wash with an outline instead of a solid bar: the row's text and
/// its coloured file icon stay as they are, whatever the accent is. A list
/// without keyboard focus keeps the colour but drops the outline.
struct SelectedRowBackground: View {
    let isFocused: Bool
    var cornerRadius: CGFloat = 6

    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        shape
            .fill(accent.fill.opacity(scheme == .dark ? (isFocused ? 0.24 : 0.13)
                                                      : (isFocused ? 0.42 : 0.24)))
            .overlay(shape.strokeBorder(accent.line(scheme).opacity(isFocused ? 0.75 : 0)))
    }
}

/// Turns the enclosing table's own selection highlight off, so
/// `SelectedRowBackground` can stand in for it. SwiftUI has no setting for the
/// highlight's colour, and dropping the List's selection would lose the arrow
/// keys.
struct HideSystemSelection: NSViewRepresentable {
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) { view.apply() }

    final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        func apply() {
            var ancestor = superview
            while let view = ancestor, !(view is NSTableView) { ancestor = view.superview }
            guard let table = ancestor as? NSTableView,
                  table.selectionHighlightStyle != .none else { return }
            table.selectionHighlightStyle = .none
        }
    }
}

/// The small primary button. `.borderedProminent` always writes in white, which
/// cannot be read on a bright accent.
struct AccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: Configuration
        @Environment(\.appAccent) private var accent
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(Style.callout.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .foregroundStyle(isEnabled ? accent.onFill : Color.secondary.opacity(0.7))
                .background(isEnabled ? accent.fill : Color.primary.opacity(0.07),
                            in: RoundedRectangle(cornerRadius: 6))
                .brightness(configuration.isPressed ? -0.12 : 0)
                .contentShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}

struct AccentProgressStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        Bar(fraction: configuration.fractionCompleted ?? 0)
    }

    private struct Bar: View {
        let fraction: Double
        @Environment(\.appAccent) private var accent
        @Environment(\.colorScheme) private var scheme

        var body: some View {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.1))
                    Capsule().fill(accent.line(scheme))
                        .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: 6)
        }
    }
}

/// The Transfers / Terminal switch. A segmented picker takes its colour from
/// the system and offers no other.
struct AccentTabs: View {
    @Binding var selection: BottomTab
    @Environment(\.appAccent) private var accent

    var body: some View {
        HStack(spacing: 2) {
            ForEach(BottomTab.allCases) { tab in
                let isOn = tab == selection
                Button { selection = tab } label: {
                    Text(tab.label)
                        .font(Style.callout.weight(.medium))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .foregroundStyle(isOn ? accent.onFill : Color.primary)
                        .background(isOn ? accent.fill : .clear, in: RoundedRectangle(cornerRadius: 5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(1)
        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
        .fixedSize()
    }
}
