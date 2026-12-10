import SwiftUI
import AppKit

/// The colour of selected rows, the active tab, primary buttons and progress.
///
/// The app's own instead of the system accent: file icons and system controls
/// keep theirs. One colour is stored and the rest is derived, so any choice
/// stays readable in both themes.
struct Accent: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    static let standard = Accent(hex: "B6FF2E")!

    static var presets: [(name: String, accent: Accent)] {
        [
            (L.accentLime, standard),
            (L.accentMint, Accent(hex: "2EFFB0")!),
            (L.accentCyan, Accent(hex: "22E6FF")!),
            (L.accentPink, Accent(hex: "FF3DC8")!),
            (L.accentYellow, Accent(hex: "FCEE0A")!),
            (L.accentBlue, Accent(hex: "0A7AFF")!),
        ]
    }

    var isPreset: Bool { Self.presets.contains { $0.accent == self } }

    private init(red: Double, green: Double, blue: Double) {
        self.red = red; self.green = green; self.blue = blue
    }

    /// Six hex digits, with or without a leading `#`.
    init?(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit),
              let value = UInt32(digits, radix: 16) else { return nil }
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }

    init?(color: Color) {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        // Rounded to what `hex` can hold, so a picked colour still equals itself
        // after being saved and read back.
        func unit(_ value: CGFloat) -> Double { (min(max(Double(value), 0), 1) * 255).rounded() / 255 }
        self.init(red: unit(rgb.redComponent), green: unit(rgb.greenComponent),
                  blue: unit(rgb.blueComponent))
    }

    var hex: String {
        func byte(_ value: Double) -> Int { Int((value * 255).rounded()) }
        return String(format: "%02X%02X%02X", byte(red), byte(green), byte(blue))
    }

    /// WCAG relative luminance.
    var luminance: Double {
        func linear(_ c: Double) -> Double {
            c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// Whether black reads better than white on a solid fill of this colour.
    var prefersBlackText: Bool { (luminance + 0.05) / 0.05 > 1.05 / (luminance + 0.05) }

    /// Darkened until a thin line of it shows up on white.
    var darkenedForWhite: Accent {
        var result = self
        while 1.05 / (result.luminance + 0.05) < 2.6 {
            result = Accent(red: result.red * 0.95, green: result.green * 0.95, blue: result.blue * 0.95)
        }
        return result
    }

    // MARK: Colours

    /// A solid fill: the active tab, a primary button.
    var fill: Color { Color(.sRGB, red: red, green: green, blue: blue) }
    var onFill: Color { prefersBlackText ? .black : .white }

    /// Thin marks on the window's own background: outlines, progress.
    func line(_ scheme: ColorScheme) -> Color { scheme == .dark ? fill : darkenedForWhite.fill }
}

/// Spelled out because the `@Entry` macro ships with Xcode, not with the
/// Command Line Tools this is built with.
private struct AccentKey: EnvironmentKey {
    static let defaultValue = Accent.standard
}

extension EnvironmentValues {
    var appAccent: Accent {
        get { self[AccentKey.self] }
        set { self[AccentKey.self] = newValue }
    }
}
