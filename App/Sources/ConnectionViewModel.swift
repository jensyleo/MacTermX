import AppKit
import Combine
import Foundation
import MacTermXCore
import SwiftTerm

enum ConsoleViewMode: String, CaseIterable, Identifiable {
    case text, hex
    var id: String { rawValue }
}

enum TerminalTypeKind: String, CaseIterable, Identifiable {
    case xterm256 = "xterm-256color"
    case vt100
    case ansi

    var id: String { rawValue }
    var label: String {
        switch self {
        case .xterm256: return "xterm-256color"
        case .vt100: return "VT100"
        case .ansi: return "ANSI"
        }
    }
}

@MainActor
final class ConnectionViewModel: ObservableObject {
    @Published private(set) var lines: [String] = []
    @Published private(set) var hexDump = ""
    @Published var lastError: String?
    @Published private(set) var state: SessionState = .disconnected
    @Published private(set) var cts = false
    @Published private(set) var dsr = false
    @Published private(set) var dcd = false
    @Published var configuration = SerialConfiguration()
    @Published var environment: SerialProfile.Environment = .lab
    @Published var lineEnding: LineEnding = .crlf
    @Published var localEcho = false
    @Published var sendAsHex = false
    @Published var encoding: TextEncodingKind = .utf8
    @Published var terminalType: TerminalTypeKind = .vt100
    @Published var scrollback: Int = 500
    @Published var redactSensitiveData = false
    @Published var captureFormat: CaptureFormat = .plainText
    /// Pause between lines when a multi-line block is sent (0 = none).
    @Published var lineDelayMs: Int = 0
    /// Set when an alert word arrives; the console shows it until dismissed.
    @Published private(set) var alertMessage: String?
    /// Progress line while a script runs.
    @Published var scriptStatus: String?
    var isRunningScript = false
    /// Received text since the script started, searched by `expect`.
    var expectBuffer = ""
    @Published private(set) var manualSignals = ModemSignals()
    @Published private(set) var captureURL: URL?
    @Published private(set) var lastCaptureHash: String?
    /// Previously sent lines, newest last — CoolTerm's "Line Mode" command
    /// recall. Navigated via explicit Up/Down buttons in the console
    /// (not the arrow keys themselves: that needs an `NSViewRepresentable`
    /// text field to intercept key events, which isn't worth it yet on
    /// top of a plain SwiftUI `TextField`).
    @Published private(set) var commandHistory: [String] = []
    private static let maxHistoryEntries = 100

    let device: SerialDevice
    private(set) var coordinator: SessionCoordinator?
    let terminalView: TerminalView = {
        var options = TerminalOptions.default
        options.termName = TerminalTypeKind.vt100.rawValue
        let view = TerminalView(frame: .zero, font: TerminalAppearance.font(name: "", size: TerminalAppearanceKeys.defaultFontSize), options: options)
        view.backspaceSendsControlH = true
        TerminalAppearance.apply(to: view)
        return view
    }()
    /// Re-applies font and colors when the Settings change. Kept apart from
    /// `subscriptions`, which is cleared whenever the coordinator changes.
    private var appearanceObserver: AnyCancellable?
    private let keyboardBridge = TerminalKeyboardBridge()
    private var subscriptions: Set<AnyCancellable> = []
    private let capture = CaptureLogger()
    /// Redacts across chunk boundaries, not per-chunk — a secret (e.g. a
    /// PEM key block) can be split across two separate reads from the
    /// device; see `StreamingRedactor`'s doc comment.
    private var streamingRedactor = StreamingRedactor()
    private var rawLog = Data()
    private var transport: ORSSerialTransport?
    /// True after an explicit Disconnect, so auto-reconnect stays off.
    private var userDisconnected = false
    private var wasConnected = false
    private var reconnectTimer: Timer?
    private static let maxRawLogBytes = 1 << 20 // 1 MiB of scrollback for the hex view

    var liveSignals: (cts: Bool, dsr: Bool, dcd: Bool)? {
        state == .connected ? (cts, dsr, dcd) : nil
    }

    var isCapturing: Bool { captureURL != nil }

    init(device: SerialDevice, initialConfiguration: SerialConfiguration? = nil, initialEnvironment: SerialProfile.Environment = .lab) {
        self.device = device
        appearanceObserver = NotificationCenter.default
            .publisher(for: UserDefaults.didChangeNotification)
            .sink { [weak self] _ in
                guard let self else { return }
                TerminalAppearance.apply(to: self.terminalView)
            }
        self.configuration = initialConfiguration ?? .fromPreferences()
        self.environment = initialEnvironment
        if initialConfiguration == nil {
            // Only apply app-wide defaults for a fresh port connection —
            // a profile (which supplied `initialConfiguration`) already
            // carries its own explicit line ending/echo choices elsewhere.
            self.lineEnding = .fromPreferences()
            self.localEcho = UserDefaults.standard.bool(forKey: AppPreferencesKeys.defaultLocalEcho)
        }
        terminalView.terminalDelegate = keyboardBridge
        keyboardBridge.onKeyboardData = { [weak self] in self?.sendKeyboard($0) }
        keyboardBridge.onRowsChanged = { [weak self] in self?.terminalRowsChanged($0) }
    }

    /// Rows the window currently shows. The switch paginates ("-- MORE --")
    /// using its own `terminal length`, which RS-232 never tells it about,
    /// so we push the value during a normal exec-mode prompt.
    private var desiredRows: Int?
    private var lastSyncedRows: Int?
    private var pendingLengthSync = false

    /// True when the switch's last output ended at a plain exec prompt
    /// (not login, not "-- MORE --", not configuration mode).
    private var atExecPrompt = false

    private func terminalRowsChanged(_ rows: Int) {
        desiredRows = rows
        if rows != lastSyncedRows { pendingLengthSync = true }
        sendPagerSyncIfNeeded()
    }

    private func syncPagerIfAtPrompt(_ data: Data) {
        // The switch often follows its prompt with escape sequences (cursor
        // show/hide). Strip them, or "CORE# " never looks like it ends the chunk.
        let tail = String(decoding: data.suffix(120), as: UTF8.self)
            .replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[A-Za-z]", with: "", options: .regularExpression)
        let lastLine = tail.split(whereSeparator: \.isNewline).last.map(String.init) ?? ""
        atExecPrompt = (lastLine.hasSuffix("# ") || lastLine.hasSuffix("> "))
            && !lastLine.contains("(config")
        sendPagerSyncIfNeeded()
    }

    private func sendPagerSyncIfNeeded() {
        guard pendingLengthSync, atExecPrompt, let rows = desiredRows,
              state == .connected, let coordinator else { return }
        pendingLengthSync = false
        lastSyncedRows = rows
        let length = min(max(rows, 10), 200)
        Task { try? await coordinator.sendUserInput(Data("terminal length \(length)\r".utf8)) }
    }

    func connect() async {
        lastSyncedRows = nil
        pendingLengthSync = true
        atExecPrompt = false
        userDisconnected = false
        stopReconnectTimer()
        do {
            let transport = try ORSSerialTransport(devicePath: device.path)
            self.transport = transport
            let profile = SerialProfile(name: device.name, environment: environment, serial: configuration)
            let coordinator = SessionCoordinator(
                profile: profile,
                transport: transport,
                termName: terminalType.rawValue,
                scrollback: scrollback,
                encoding: encoding
            )
            coordinator.terminal.onUpdate = { [weak self] in self?.refreshBuffer() }
            coordinator.onRawIncomingData = { [weak self] in self?.handleRawIncoming($0) }
            subscriptions.removeAll()
            coordinator.$state.sink { [weak self] in self?.stateChanged($0) }.store(in: &subscriptions)
            coordinator.$cts.sink { [weak self] in self?.cts = $0 }.store(in: &subscriptions)
            coordinator.$dsr.sink { [weak self] in self?.dsr = $0 }.store(in: &subscriptions)
            coordinator.$dcd.sink { [weak self] in self?.dcd = $0 }.store(in: &subscriptions)
            self.coordinator = coordinator
            await coordinator.connect()
        } catch {
            lastError = String(describing: error)
        }
    }

    func disconnect() async {
        userDisconnected = true
        wasConnected = false
        stopReconnectTimer()
        await coordinator?.disconnect()
    }

    private func stateChanged(_ newState: SessionState) {
        state = newState
        switch newState {
        case .connected:
            wasConnected = true
        case .failed, .disconnected:
            // The port went away without the user asking: wait for it to come back.
            if wasConnected, !userDisconnected, UserDefaults.standard.bool(forKey: AppPreferencesKeys.autoReconnect) {
                startReconnectTimer()
            }
        default:
            break
        }
    }

    private func startReconnectTimer() {
        guard reconnectTimer == nil else { return }
        lastError = "Port lost. Reconnecting when it is plugged in again…"
        reconnectTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.attemptReconnect() }
        }
    }

    private func stopReconnectTimer() {
        reconnectTimer?.invalidate()
        reconnectTimer = nil
    }

    private func attemptReconnect() {
        guard FileManager.default.fileExists(atPath: device.path), state != .connected else { return }
        stopReconnectTimer()
        lastError = nil
        Task { await connect() }
    }

    /// Sends a BREAK on the open port (used by routers to enter ROM monitor).
    func sendBreak() async {
        guard let transport, state == .connected else { return }
        do {
            try await transport.sendBreak()
        } catch {
            lastError = "Send Break failed: \(error)"
        }
    }

    func clearAlert() {
        alertMessage = nil
    }

    func send(_ text: String) async {
        if sendAsHex {
            guard let bytes = HexDump.parse(text) else {
                lastError = "Invalid hex — use pairs of hex digits, e.g. \"41 0D 0A\"."
                return
            }
            recordHistory(text)
            await sendRaw(bytes)
            return
        }
        recordHistory(text)
        let lines = text.components(separatedBy: "\n")
        for (index, line) in lines.enumerated() {
            await sendRaw(Data((line + lineEnding.bytes).utf8))
            if index < lines.count - 1, lineDelayMs > 0 {
                try? await Task.sleep(nanoseconds: UInt64(lineDelayMs) * 1_000_000)
            }
        }
    }

    func sendMacro(_ macro: MacroCommand) async {
        let expanded = MacroExpander.expand(macro, profileName: device.name)
        await sendRaw(Data(expanded.utf8))
    }

    private func recordHistory(_ text: String) {
        guard !text.isEmpty else { return }
        commandHistory.append(text)
        if commandHistory.count > Self.maxHistoryEntries {
            commandHistory.removeFirst(commandHistory.count - Self.maxHistoryEntries)
        }
    }

    func sendRaw(_ payload: Data) async {
        guard let coordinator else { return }
        if localEcho {
            coordinator.terminal.feed(payload)
        }
        do {
            try await coordinator.sendUserInput(payload)
        } catch {
            lastError = String(describing: error)
        }
    }

    func setManualSignals(_ signals: ModemSignals) {
        manualSignals = signals
        guard let coordinator else { return }
        Task {
            do {
                try await coordinator.setSignals(signals)
            } catch {
                lastError = String(describing: error)
            }
        }
    }

    func startCapture(to url: URL) {
        do {
            try capture.start(to: url, format: captureFormat)
            captureURL = url
            lastCaptureHash = nil
            streamingRedactor = StreamingRedactor()
        } catch {
            lastError = String(describing: error)
        }
    }

    func stopCapture() {
        if redactSensitiveData {
            capture.append(streamingRedactor.flush())
        }
        lastCaptureHash = capture.stop()
        captureURL = nil
    }

    private func sendKeyboard(_ data: Data) {
        guard let coordinator, state == .connected else { return }
        Task {
            do {
                try await coordinator.sendUserInput(data)
            } catch {
                lastError = String(describing: error)
            }
        }
    }

    private func handleRawIncoming(_ data: Data) {
        let text = String(data: data, encoding: .utf8)
        terminalView.feed(byteArray: ArraySlice([UInt8](highlighted(data, text: text))))
        checkAlerts(in: text)
        if isRunningScript, let text {
            expectBuffer = String((expectBuffer + text).suffix(64 * 1024))
        }
        syncPagerIfAtPrompt(data)
        capture.append(redactSensitiveData ? streamingRedactor.process(data) : data)
        rawLog.append(data)
        if rawLog.count > Self.maxRawLogBytes {
            rawLog.removeFirst(rawLog.count - Self.maxRawLogBytes)
        }
        hexDump = HexDump.format(rawLog)
    }

    /// Wraps configured keywords in yellow bold SGR codes before the terminal
    /// sees them. Only the terminal view gets the colors; captures and the
    /// hex view keep the raw bytes.
    private func highlighted(_ data: Data, text: String?) -> Data {
        let words = Self.keywordList(UserDefaults.standard.string(forKey: AppPreferencesKeys.highlightWords))
        guard !words.isEmpty, let text else { return data }
        var result = text
        for word in words {
            var out = ""
            var rest = Substring(result)
            while let range = rest.range(of: word, options: .caseInsensitive) {
                out += rest[..<range.lowerBound]
                out += "\u{1B}[1;33m" + rest[range] + "\u{1B}[0m"
                rest = rest[range.upperBound...]
            }
            out += rest
            result = out
        }
        return Data(result.utf8)
    }

    /// Raises the alert banner when an alert word arrives in the stream.
    private func checkAlerts(in text: String?) {
        // Before the user has ever saved the field, use the recommended list.
        let stored = UserDefaults.standard.string(forKey: AppPreferencesKeys.alertWords)
        let words = Self.keywordList(stored ?? AppPreferencesKeys.recommendedAlertWords)
        guard !words.isEmpty, let text else { return }
        guard let word = words.first(where: { text.localizedStandardContains($0) }) else { return }
        alertMessage = "“\(word)” seen on \(device.name)"
        NSSound(named: "Funk")?.play()
        if !NSApp.isActive {
            NSApp.requestUserAttention(.criticalRequest)
        }
    }

    /// Splits a comma-separated preference into trimmed, non-empty words.
    static func keywordList(_ raw: String?) -> [String] {
        (raw ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private func refreshBuffer() {
        lines = coordinator?.terminal.snapshotLines() ?? []
    }
}
