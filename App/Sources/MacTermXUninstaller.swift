import AppKit

/// "Uninstall MacTermX…" (Help menu). A real, in-app command: it confirms,
/// clears macOS's own bookkeeping about the app, and moves the app bundle
/// to the Trash. It never deletes permanently.
///
/// Deliberately keeps `~/Library/Application Support/MacTermX/` (saved
/// serial profiles, macros, and anything else the user built up). Only
/// the app itself and its housekeeping data go.
enum MacTermXUninstaller {
    /// Shows a confirmation `NSAlert` and only proceeds if the user agrees.
    /// Called from a SwiftUI menu `Button`, so it always runs on the main thread.
    @MainActor
    static func confirmAndRun() {
        let alert = NSAlert()
        alert.messageText = "Uninstall MacTermX?"
        alert.informativeText = """
        This resets MacTermX's own macOS permission grants, removes its preferences, caches, and saved window state, and moves MacTermX.app to the Trash.

        Your saved profiles and macros (in Application Support) are kept.

        MacTermX will quit right after.
        """
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Uninstall")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        run()
    }

    @MainActor
    private static func run() {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.jensyleo.mactermx"
        let fileManager = FileManager.default
        let home = fileManager.homeDirectoryForCurrentUser

        runTool("/usr/bin/tccutil", ["reset", "All", bundleID])

        for relativePath in [
            "Library/Preferences/\(bundleID).plist",
            "Library/Caches/\(bundleID)",
            "Library/Saved Application State/\(bundleID).savedState",
            "Library/HTTPStorages/\(bundleID)",
        ] {
            try? fileManager.removeItem(at: home.appendingPathComponent(relativePath))
        }
        runTool("/usr/bin/defaults", ["delete", bundleID])

        let lsregister = "/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"
        let appURL = Bundle.main.bundleURL
        runTool(lsregister, ["-u", appURL.path])

        // Moves the running app to the Trash, then quits once that's done.
        // Quits anyway if the move fails, so the app isn't left half-removed.
        NSWorkspace.shared.recycle([appURL]) { _, _ in
            DispatchQueue.main.async {
                NSApp.terminate(nil)
            }
        }
    }

    private static func runTool(_ path: String, _ arguments: [String]) {
        guard FileManager.default.isExecutableFile(atPath: path) else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        try? process.run()
        process.waitUntilExit()
    }
}
