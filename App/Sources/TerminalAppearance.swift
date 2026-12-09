import AppKit
import SwiftTerm
import SwiftUI

/// Terminal text appearance (font, size, colors) stored in UserDefaults.
/// Empty values mean "use the default", so a fresh install looks unchanged.
enum TerminalAppearanceKeys {
    static let fontName = "terminal.fontName"
    static let fontSize = "terminal.fontSize"
    static let foregroundHex = "terminal.foregroundHex"
    static let backgroundHex = "terminal.backgroundHex"

    static let defaultFontSize: Double = 13
    static let fontSizeRange: ClosedRange<Double> = 9...36
}

enum TerminalAppearance {
    /// The font to render with: the chosen family at the chosen size, or the
    /// system monospaced font if none is chosen or the family is unavailable.
    static func font(name: String, size: Double) -> NSFont {
        let clamped = min(max(size, TerminalAppearanceKeys.fontSizeRange.lowerBound), TerminalAppearanceKeys.fontSizeRange.upperBound)
        if !name.isEmpty, let font = NSFont(name: name, size: clamped) {
            return font
        }
        return NSFont.monospacedSystemFont(ofSize: clamped, weight: .regular)
    }

    /// Monospaced font families installed on this Mac, sorted for the picker.
    static var monospacedFamilies: [String] {
        NSFontManager.shared.availableFontFamilies
            .filter { family in
                guard let font = NSFont(name: family, size: 13) else { return false }
                return font.isFixedPitch
            }
            .sorted()
    }

    /// Applies the stored appearance to a live terminal view.
    @MainActor
    static func apply(to view: TerminalView, defaults: UserDefaults = .standard) {
        let name = defaults.string(forKey: TerminalAppearanceKeys.fontName) ?? ""
        let size = defaults.object(forKey: TerminalAppearanceKeys.fontSize) as? Double ?? TerminalAppearanceKeys.defaultFontSize
        view.font = font(name: name, size: size)

        if let fg = color(hex: defaults.string(forKey: TerminalAppearanceKeys.foregroundHex)) {
            view.nativeForegroundColor = fg
        }
        if let bg = color(hex: defaults.string(forKey: TerminalAppearanceKeys.backgroundHex)) {
            view.nativeBackgroundColor = bg
        }
    }

    /// Parses "#RRGGBB"; returns nil for empty or malformed input.
    static func color(hex: String?) -> NSColor? {
        guard var text = hex?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        return NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    /// "#RRGGBB" for a color, in sRGB.
    static func hex(for color: NSColor) -> String? {
        guard let srgb = color.usingColorSpace(.sRGB) else { return nil }
        let r = Int(round(srgb.redComponent * 255))
        let g = Int(round(srgb.greenComponent * 255))
        let b = Int(round(srgb.blueComponent * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
