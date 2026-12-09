import MacTermXCore
import SwiftUI

struct TerminalConsoleView: View {
    @StateObject var viewModel: ConnectionViewModel
    @ObservedObject var profiles: ProfilesViewModel
    @State private var input = ""
    @State private var historyIndex: Int?
    @State private var showingSettings = false
    @State private var viewMode: ConsoleViewMode = .text
    @State private var showingCaptureSavePanel = false
    @State private var showingSaveProfileAlert = false
    @State private var newProfileName = ""
    @State private var showingTransfer = false
    @StateObject private var fileTransfer = FileTransferViewModel()
    @StateObject private var macrosViewModel: MacrosViewModel
    @State private var showingMacros = false
    @State private var pendingDangerousMacro: MacroCommand?
    @State private var pendingMultilineSend: String?
    @State private var showingFind = false
    @State private var findText = ""
    @State private var showingScript = false
    @State private var scriptText = ""
    @AppStorage(AppPreferencesKeys.consoleTheme) private var consoleThemeRaw = ConsoleTheme.classicGreen.rawValue
    private var consoleTheme: ConsoleTheme { ConsoleTheme(rawValue: consoleThemeRaw) ?? .classicGreen }

    init(viewModel: ConnectionViewModel, profiles: ProfilesViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.profiles = profiles
        _macrosViewModel = StateObject(wrappedValue: MacrosViewModel(deviceKey: viewModel.device.path))
    }

    var body: some View {
        VStack(spacing: 0) {
            if viewModel.environment == .production {
                Text("PRODUCTION")
                    .font(.caption.bold())
                    .frame(maxWidth: .infinity)
                    .padding(4)
                    .background(Color.red)
                    .foregroundStyle(.white)
            }

            HStack {
                Picker("View", selection: $viewMode) {
                    Text("Terminal").tag(ConsoleViewMode.text)
                    Text("Hex").tag(ConsoleViewMode.hex)
                }
                .pickerStyle(.segmented)
            }
            .padding(8)

            if let alert = viewModel.alertMessage {
                HStack {
                    Label(alert, systemImage: "bell.badge.fill")
                    Spacer()
                    Button("Dismiss") { viewModel.clearAlert() }
                }
                .font(.callout)
                .padding(8)
                .frame(maxWidth: .infinity)
                .background(Color.orange.opacity(0.25))
            }

            if viewMode == .text {
                if showingFind {
                    HStack {
                        TextField("Find in output", text: $findText)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(findNext)
                        Button("Next", action: findNext)
                            .disabled(findText.isEmpty)
                        Button("Done") { showingFind = false }
                    }
                    .padding(8)
                }
                InteractiveTerminal(view: viewModel.terminalView)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // Hidden shortcut: ⌘F opens the find bar.
                    .background(
                        Button("Find") { showingFind = true }
                            .keyboardShortcut("f", modifiers: .command)
                            .opacity(0)
                    )
            } else {
                ScrollView {
                    Text(rawDisplayText)
                        .font(.system(.body, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .textSelection(.enabled)
                }
                .background(consoleTheme.background)
                .foregroundStyle(consoleTheme.foreground)
            }

            if !macrosViewModel.macros.isEmpty {
                Divider()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(macrosViewModel.macros) { macro in
                            Button(macro.name) { trigger(macro) }
                                .disabled(viewModel.state != .connected)
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .frame(height: 32)
            }

            if viewMode == .hex {
                Divider()

                HStack {
                    Button("Previous Command", systemImage: "chevron.up") { recallHistory(offset: -1) }
                        .disabled(viewModel.commandHistory.isEmpty)
                    Button("Next Command", systemImage: "chevron.down") { recallHistory(offset: 1) }
                        .disabled(historyIndex == nil)
                    TextField(viewModel.sendAsHex ? "Send hex, e.g. 41 0D 0A…" : "Send text or command…", text: $input)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(send)
                    Toggle("Hex", isOn: $viewModel.sendAsHex)
                        .toggleStyle(.checkbox)
                    Button("Send", action: send)
                        .disabled(viewModel.state != .connected)
                }
                .padding(8)
            }

            Divider()

            HStack {
                statusLabel
                signalIndicators
                Spacer()
                if let progress = viewModel.scriptStatus {
                    Text(progress)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let error = viewModel.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Spacer()
                captureButton
                connectButton
            }
            .padding(8)
        }
        .navigationTitle(viewModel.device.name)
        .toolbar {
            // Session actions: things you do while talking to the device.
            ToolbarItemGroup {
                Button("Transfer Files…", systemImage: "arrow.up.arrow.down.circle") {
                    if let coordinator = viewModel.coordinator {
                        fileTransfer.attach(coordinator)
                        showingTransfer = true
                    }
                }
                .disabled(viewModel.state != .connected)
                Button("Quick Commands…", systemImage: "bolt") {
                    showingMacros = true
                }
                Button("Run Script…", systemImage: "text.badge.checkmark") {
                    showingScript = true
                }
                .disabled(viewModel.state != .connected)
                Button("Send Break", systemImage: "bolt.horizontal") {
                    Task { await viewModel.sendBreak() }
                }
                .help("Hold the line low for about 300 ms. Routers use this to enter ROM monitor mode.")
                .disabled(viewModel.state != .connected)
            }
            // Session configuration: things about how the session is set up.
            ToolbarItemGroup {
                Button("Save as Profile…", systemImage: "square.and.arrow.down") {
                    newProfileName = viewModel.device.name
                    showingSaveProfileAlert = true
                }
                Button("Settings", systemImage: "gearshape") {
                    showingSettings = true
                }
            }
        }
        .sheet(isPresented: $showingTransfer) {
            FileTransferView(viewModel: fileTransfer)
        }
        .sheet(isPresented: $showingMacros) {
            MacrosView(viewModel: macrosViewModel)
        }
        .sheet(isPresented: $showingScript) {
            scriptSheet
        }
        .sheet(isPresented: Binding(
            get: { pendingMultilineSend != nil },
            set: { if !$0 { pendingMultilineSend = nil } }
        )) {
            if let text = pendingMultilineSend {
                multilinePreview(text)
            }
        }
        .alert(
            "Send \"\(pendingDangerousMacro?.name ?? "")\"?",
            isPresented: Binding(
                get: { pendingDangerousMacro != nil },
                set: { if !$0 { pendingDangerousMacro = nil } }
            )
        ) {
            Button("Send", role: .destructive) {
                if let macro = pendingDangerousMacro {
                    Task { await viewModel.sendMacro(macro) }
                }
                pendingDangerousMacro = nil
            }
            Button("Cancel", role: .cancel) { pendingDangerousMacro = nil }
        } message: {
            Text("This command is marked as requiring confirmation before it's sent to the device.")
        }
        .alert("Save Profile", isPresented: $showingSaveProfileAlert) {
            TextField("Profile Name", text: $newProfileName)
            Button("Save") {
                let profile = SerialProfile(
                    name: newProfileName,
                    environment: viewModel.environment,
                    deviceMatch: .init(
                        vendorId: viewModel.device.vendorId,
                        productId: viewModel.device.productId,
                        serialNumber: viewModel.device.serialNumber
                    ),
                    serial: viewModel.configuration
                )
                profiles.save(profile)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if viewModel.device.vendorId == nil {
                Text("This device doesn't report a USB vendor/product ID, so this profile may not auto-match it again later.")
            }
        }
        .sheet(isPresented: $showingSettings) {
            PortSettingsView(
                configuration: $viewModel.configuration,
                environment: $viewModel.environment,
                lineEnding: $viewModel.lineEnding,
                lineDelayMs: $viewModel.lineDelayMs,
                localEcho: $viewModel.localEcho,
                encoding: $viewModel.encoding,
                terminalType: $viewModel.terminalType,
                scrollback: $viewModel.scrollback,
                redactSensitiveData: $viewModel.redactSensitiveData,
                captureFormat: $viewModel.captureFormat,
                liveSignals: viewModel.liveSignals,
                manualSignals: viewModel.manualSignals,
                onManualSignalsChange: { viewModel.setManualSignals($0) },
                isConnected: viewModel.state == .connected
            )
        }
        .fileExporter(
            isPresented: $showingCaptureSavePanel,
            document: CaptureFilePlaceholder(),
            contentType: .plainText,
            defaultFilename: "\(viewModel.device.name)-\(Self.captureStamp()).\(captureFileExtension)"
        ) { result in
            if case .success(let url) = result {
                viewModel.startCapture(to: url)
            }
        }
    }

    private var scriptSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Run Script")
                .font(.headline)
            Text("One command per line: send TEXT, expect TEXT [timeout N], wait MS, break. Lines starting with # are comments. The script stops at the first expect that times out.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $scriptText)
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 220)
                .border(Color.secondary.opacity(0.3))
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { showingScript = false }
                Button("Run") {
                    let script = scriptText
                    showingScript = false
                    Task { await viewModel.runScript(script) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(scriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding()
        .frame(width: 520)
    }

    private func findNext() {
        guard !findText.isEmpty else { return }
        _ = viewModel.terminalView.findNext(findText)
    }

    private static func captureStamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }

    private var captureFileExtension: String {
        switch viewModel.captureFormat {
        case .plainText, .plainTextTimestamped: return "txt"
        case .jsonl: return "jsonl"
        case .binaryRaw: return "bin"
        }
    }

    private var rawDisplayText: String {
        viewMode == .text ? viewModel.lines.joined(separator: "\n") : viewModel.hexDump
    }

    @ViewBuilder
    private var signalIndicators: some View {
        if let signals = viewModel.liveSignals {
            HStack(spacing: 6) {
                signalDot("CTS", on: signals.cts)
                signalDot("DSR", on: signals.dsr)
                signalDot("DCD", on: signals.dcd)
            }
            .padding(.leading, 8)
        }
    }

    private func signalDot(_ label: String, on: Bool) -> some View {
        HStack(spacing: 2) {
            Circle().fill(on ? Color.green : Color.gray.opacity(0.3)).frame(width: 6, height: 6)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(label) \(on ? "active" : "inactive")"))
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch viewModel.state {
        case .disconnected:
            Label("Disconnected", systemImage: "circle")
                .foregroundStyle(.secondary)
        case .opening:
            Label("Connecting…", systemImage: "circle.dotted")
                .foregroundStyle(.orange)
        case .connected:
            Label("Connected", systemImage: "circle.fill")
                .foregroundStyle(.green)
        case .transferring:
            Label("Transferring…", systemImage: "arrow.up.arrow.down.circle")
                .foregroundStyle(.blue)
        case .closing:
            Label("Closing…", systemImage: "circle.dotted")
                .foregroundStyle(.orange)
        case .failed(let message):
            Label("Failed: \(message)", systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(.red)
        }
    }

    @ViewBuilder
    private var captureButton: some View {
        if viewModel.isCapturing {
            Button("Stop Capture", systemImage: "record.circle.fill") {
                viewModel.stopCapture()
            }
            .foregroundStyle(.red)
        } else {
            Button("Capture to File…", systemImage: "record.circle") {
                showingCaptureSavePanel = true
            }
            .help(viewModel.lastCaptureHash.map { "Last capture SHA-256: \($0)" } ?? "")
        }
    }

    @ViewBuilder
    private var connectButton: some View {
        if viewModel.state == .connected || viewModel.state == .opening {
            Button("Disconnect") { Task { await viewModel.disconnect() } }
        } else {
            Button("Connect") { Task { await viewModel.connect() } }
        }
    }

    private func send() {
        guard !input.isEmpty else { return }
        let text = input
        input = ""
        historyIndex = nil
        if text.contains("\n") {
            pendingMultilineSend = text
        } else {
            Task { await viewModel.send(text) }
        }
    }

    /// Walks `viewModel.commandHistory`: `offset: -1` recalls the
    /// previous command, `+1` moves toward the most recent (and back to
    /// an empty field once past the newest entry).
    private func recallHistory(offset: Int) {
        let history = viewModel.commandHistory
        guard !history.isEmpty else { return }
        let newIndex = (historyIndex ?? history.count) + offset
        guard newIndex >= 0 else { return }
        if newIndex >= history.count {
            historyIndex = nil
            input = ""
        } else {
            historyIndex = newIndex
            input = history[newIndex]
        }
    }

    private func multilinePreview(_ text: String) -> some View {
        let lineCount = text.components(separatedBy: "\n").count
        return VStack(alignment: .leading, spacing: 12) {
            Text("Send \(lineCount) lines?")
                .font(.headline)
            Text("This looks like a multi-line paste. Each line will be sent as typed — review it before it goes to the device.")
                .font(.caption)
                .foregroundStyle(.secondary)
            ScrollView {
                Text(text)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 240)
            .padding(6)
            .background(Color.black.opacity(0.05))
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { pendingMultilineSend = nil }
                Button("Send") {
                    pendingMultilineSend = nil
                    Task { await viewModel.send(text) }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 420)
    }

    private func trigger(_ macro: MacroCommand) {
        if macro.isDangerous {
            pendingDangerousMacro = macro
        } else {
            Task { await viewModel.sendMacro(macro) }
        }
    }
}
