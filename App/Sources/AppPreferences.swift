import Foundation
import MacTermXCore
import SwiftUI

/// App-level defaults (Settings scene, ⌘,) — distinct from `PortSettingsView`,
/// which configures the *current* connection. These are just the starting
/// point for a newly opened session; nothing here is enforced afterward.
enum AppPreferencesKeys {
    static let defaultBaudRate = "defaultBaudRate"
    static let defaultLineEnding = "defaultLineEnding"
    static let defaultLocalEcho = "defaultLocalEcho"
    static let consoleTheme = "consoleTheme"
    static let highlightWords = "terminal.highlightWords"
    static let alertWords = "terminal.alertWords"
    static let autoReconnect = "terminal.autoReconnect"

    /// Recommended alert words, grouped by what they signal:
    /// - Login prompts: the device is asking for credentials.
    /// - Severity keywords: RFC 5424 syslog levels (emerg, alert, crit, err, warning)
    ///   plus the words vendors use for failures.
    /// - Link and restart events: a port or the device changed state.
    /// - Security: a login or access was refused.
    /// - Hardware: heat or power problems that can take a device down.
    static let recommendedAlertWords = [
        // Login prompts
        "Username:", "login:", "Password:",
        // Severity keywords (RFC 5424) and failure words
        "emerg", "alert", "crit", "critical", "error", "fail", "failed", "fatal", "panic",
        // Link and restart events
        "link down", "unreachable", "reboot", "reload",
        // Security
        "denied", "unauthorized", "authentication failed",
        // Hardware
        "overheat", "temperature", "fan fail", "power supply",
    ].joined(separator: ", ")
}

enum ConsoleTheme: String, CaseIterable, Identifiable {
    case classicGreen
    case neutral

    var id: String { rawValue }

    var label: String {
        switch self {
        case .classicGreen: return "Classic Green"
        case .neutral: return "Neutral"
        }
    }

    var background: Color {
        switch self {
        case .classicGreen: return .black
        case .neutral: return Color(nsColor: .textBackgroundColor)
        }
    }

    var foreground: Color {
        switch self {
        case .classicGreen: return .green
        case .neutral: return Color(nsColor: .textColor)
        }
    }
}

extension SerialConfiguration {
    /// Seeds a fresh configuration from the app's stored preferences,
    /// falling back to `SerialConfiguration`'s own defaults for anything
    /// not yet set (first launch).
    static func fromPreferences() -> SerialConfiguration {
        var config = SerialConfiguration()
        let defaults = UserDefaults.standard
        let storedBaud = defaults.integer(forKey: AppPreferencesKeys.defaultBaudRate)
        if storedBaud > 0 {
            config.baudRate = storedBaud
        }
        return config
    }
}

extension LineEnding {
    static func fromPreferences() -> LineEnding {
        guard let raw = UserDefaults.standard.string(forKey: AppPreferencesKeys.defaultLineEnding),
              let ending = LineEnding(rawValue: raw) else {
            return .crlf
        }
        return ending
    }
}

struct AppPreferencesView: View {
    @AppStorage(AppPreferencesKeys.defaultBaudRate) private var defaultBaudRate = 9_600
    @AppStorage(AppPreferencesKeys.defaultLineEnding) private var defaultLineEnding = LineEnding.crlf.rawValue
    @AppStorage(AppPreferencesKeys.defaultLocalEcho) private var defaultLocalEcho = false
    @AppStorage(AppPreferencesKeys.consoleTheme) private var consoleTheme = ConsoleTheme.classicGreen.rawValue
    @AppStorage(AppPreferencesKeys.highlightWords) private var highlightWords = ""
    @AppStorage(AppPreferencesKeys.alertWords) private var alertWords = AppPreferencesKeys.recommendedAlertWords
    @AppStorage(AppPreferencesKeys.autoReconnect) private var autoReconnect = false
    @AppStorage(TerminalAppearanceKeys.fontName) private var terminalFontName = ""
    @AppStorage(TerminalAppearanceKeys.fontSize) private var terminalFontSize = TerminalAppearanceKeys.defaultFontSize
    @AppStorage(TerminalAppearanceKeys.foregroundHex) private var terminalForegroundHex = ""
    @AppStorage(TerminalAppearanceKeys.backgroundHex) private var terminalBackgroundHex = ""

    /// Bridges a stored "#RRGGBB" string to the ColorPicker's Color.
    /// Unset values show the fallback; picking a color stores it.
    private func colorBinding(_ hex: Binding<String>, fallback: NSColor) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: TerminalAppearance.color(hex: hex.wrappedValue) ?? fallback) },
            set: { hex.wrappedValue = TerminalAppearance.hex(for: NSColor($0)) ?? "" }
        )
    }

    private static let commonBaudRates = [300, 1200, 2400, 4800, 9600, 19200, 38400, 57600, 115_200, 230_400]

    var body: some View {
        Form {
            Section("New Session Defaults") {
                Picker("Baud Rate", selection: $defaultBaudRate) {
                    ForEach(Self.commonBaudRates, id: \.self) { Text("\($0)").tag($0) }
                }
                Picker("Line Ending on Send", selection: $defaultLineEnding) {
                    ForEach(LineEnding.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Toggle("Local Echo", isOn: $defaultLocalEcho)
                Text("Applies to newly opened sessions only — reconnecting an already-open tab keeps its current settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Appearance") {
                Picker("Console Theme", selection: $consoleTheme) {
                    ForEach(ConsoleTheme.allCases) { Text($0.label).tag($0.rawValue) }
                }
            }

            Section("Terminal Text") {
                Picker("Font", selection: $terminalFontName) {
                    Text("System Monospaced").tag("")
                    ForEach(TerminalAppearance.monospacedFamilies, id: \.self) { Text($0).tag($0) }
                }
                Stepper("Size: \(Int(terminalFontSize)) pt", value: $terminalFontSize, in: TerminalAppearanceKeys.fontSizeRange, step: 1)
                ColorPicker("Text color", selection: colorBinding($terminalForegroundHex, fallback: .textColor), supportsOpacity: false)
                ColorPicker("Background color", selection: colorBinding($terminalBackgroundHex, fallback: .textBackgroundColor), supportsOpacity: false)
                Text("login: admin  Password:  0 errors, 1 warning")
                    .font(Font(TerminalAppearance.font(name: terminalFontName, size: terminalFontSize)))
                    .foregroundStyle(Color(nsColor: TerminalAppearance.color(hex: terminalForegroundHex) ?? .textColor))
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: TerminalAppearance.color(hex: terminalBackgroundHex) ?? .textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                Text("Applies to open sessions right away. Colors left unset use the terminal's defaults.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Reset Terminal Text") {
                    terminalFontName = ""
                    terminalFontSize = TerminalAppearanceKeys.defaultFontSize
                    terminalForegroundHex = ""
                    terminalBackgroundHex = ""
                }
            }

            Section("Terminal Helpers") {
                TextField("Highlight words", text: $highlightWords, prompt: Text("error, down, warning"))
                Text("Shown in yellow in the terminal. Separate words with commas. Case is ignored.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Alert words", text: $alertWords, prompt: Text("Username:, error, link down"))
                Text("A sound and a banner when one of these arrives. Separate words with commas. Clear the field to turn alerts off.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Restore Recommended Alert Words") {
                    alertWords = AppPreferencesKeys.recommendedAlertWords
                }
                Toggle("Reconnect automatically when the port returns", isOn: $autoReconnect)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 760)
        .padding()
    }
}
