// MacTermX — a native serial terminal for macOS.
// Copyright (C) 2026 Jensy Leonardo Martínez Cruz
//
// This program is free software under the GNU General Public License v3.0
// or later. It comes with ABSOLUTELY NO WARRANTY. See the LICENSE file.

import Foundation

/// One page of the Help window: a sidebar of topics, each split into
/// sections. Same shape as ROMForge's `HelpTopic`, so the two apps read the
/// same way.
struct HelpTopic: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    let sections: [HelpSection]

    static func == (lhs: HelpTopic, rhs: HelpTopic) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct HelpSection: Identifiable, Hashable {
    let id = UUID()
    var heading: String?
    var paragraphs: [String] = []
    /// Term-and-explanation rows, for actions and settings listed one after
    /// another.
    var rows: [Row] = []

    struct Row: Identifiable, Hashable {
        let id = UUID()
        let term: String
        let detail: String
        /// A quiet tag beside the term, such as a default value.
        var note: String?
    }
}

enum HelpLibrary {
    static let topics: [HelpTopic] = [
        HelpTopic(id: "getting-started", title: "Getting Started", symbol: "play.circle", sections: [
            HelpSection(paragraphs: [
                "MacTermX talks to serial devices such as network switch consoles, routers, microcontrollers, and industrial equipment through a USB-to-serial adapter. Plug the adapter in, pick the port, and you get a live terminal.",
                "The defaults match the most common console setup: 9600 baud, 8 data bits, no parity, 1 stop bit (9600 8N1), no flow control.",
            ]),
            HelpSection(heading: "First connection", rows: [
                .init(term: "1. Plug in the adapter", detail: "The port appears in the Ports list on the left within a moment. Press Refresh (⟳ in the toolbar) if it does not."),
                .init(term: "2. Double-click the port", detail: "Opens a session tab and connects in one step."),
                .init(term: "3. Type", detail: "Terminal view sends keystrokes straight to the device. Nothing else needs to be set up."),
            ]),
        ]),

        HelpTopic(id: "ports", title: "Ports and Connecting", symbol: "cable.connector", sections: [
            HelpSection(paragraphs: [
                "The Ports tab lists every serial port macOS currently sees, with its device path and, for USB adapters, its vendor and product ID (VID/PID). A port appears only while its adapter is plugged in.",
            ]),
            HelpSection(heading: "Mouse actions on a port", rows: [
                .init(term: "Click", detail: "Selects the port and opens its session tab without connecting."),
                .init(term: "Double-click", detail: "Opens the session tab and connects.", note: "Fastest way to start"),
                .init(term: "Right-click", detail: "Opens the context menu: Connect, Open Session Without Connecting, Copy Device Path, and Copy VID/PID for USB adapters."),
            ]),
            HelpSection(heading: "Automatic reconnect", paragraphs: [
                "With Settings → Terminal Helpers → Reconnect automatically turned on, a session whose adapter was unplugged reconnects as soon as the same port is plugged in again. Pressing Disconnect turns the wait off.",
            ]),
            HelpSection(heading: "Session tabs", paragraphs: [
                "Each port opens in its own tab. Opening a port that already has a tab switches to that tab instead of creating a second one, so one physical port is never opened twice.",
                "Closing a tab while a file transfer is running asks for confirmation first, because the transfer would be cut off.",
            ]),
            HelpSection(heading: "Status", rows: [
                .init(term: "Disconnected", detail: "Session open, port closed."),
                .init(term: "Connecting…", detail: "Opening the port."),
                .init(term: "Connected", detail: "Data flows both ways."),
                .init(term: "Failed", detail: "The port could not be opened or was lost. The message after the word tells you why. Common causes are another program holding the port, or the adapter being unplugged."),
            ]),
        ]),

        HelpTopic(id: "terminal", title: "Terminal View", symbol: "terminal", sections: [
            HelpSection(paragraphs: [
                "Terminal is the default view. It emulates a VT100 terminal, so full-screen menus, cursor movement, colors, and line editing from the device render as they would in a real terminal. The keyboard goes straight to the device; there is no separate input box in this view.",
                "The terminal grid resizes with the window. Making the window bigger shows more rows and columns; the text size stays the same.",
            ]),
            HelpSection(heading: "Keys", rows: [
                .init(term: "Return", detail: "Sends a carriage return (CR, 0x0D), which is what consoles expect for Enter."),
                .init(term: "Delete / Backspace", detail: "Sends Control-H (0x08), which most device consoles expect."),
                .init(term: "Control-C", detail: "Sends 0x03 to the device, which interrupts a running command there."),
                .init(term: "Arrow keys", detail: "Send the VT100 cursor sequences, so history and line editing on the device work."),
            ]),
            HelpSection(heading: "Pagers on network switches", paragraphs: [
                "Network switches and routers page long output with “-- MORE --”. Their page size comes from the device, not from the window, and a serial cable does not carry the window size to the device.",
                "MacTermX fixes this automatically: when you connect and whenever you resize the window, it sends `terminal length N` (N = the rows on screen, between 10 and 200) at a normal prompt. The command appears in the terminal like any other line you type. It is session-only on the switch, so the saved configuration does not change.",
                "The sync waits for a plain prompt (CORE# or CORE>). It does not send during login, inside “-- MORE --”, or in configuration mode, where the command would be rejected.",
            ]),
        ]),

        HelpTopic(id: "find-alerts", title: "Find, Highlights and Alerts", symbol: "magnifyingglass", sections: [
            HelpSection(heading: "Find in output", rows: [
                .init(term: "⌘F", detail: "Opens the find bar above the terminal. Type text and press Return to jump to the next match."),
                .init(term: "Done", detail: "Closes the find bar. Matches are highlighted by the terminal itself."),
            ]),
            HelpSection(heading: "Highlight words", paragraphs: [
                "Settings → Terminal Helpers → Highlight words lists words that show in yellow in the terminal, such as `error, down, warning`. Matching ignores case. The highlight only changes what the terminal shows: captures and the hex view keep the device’s exact bytes.",
            ]),
            HelpSection(heading: "Alert words", paragraphs: [
                "Settings → Terminal Helpers → Alert words lists text that should get your attention, such as `Password:` or `login:`. When one arrives, the app plays a sound, shows an orange banner above the terminal, and bounces the Dock icon if MacTermX is in the background. Click Dismiss to hide the banner.",
            ]),
        ]),

        HelpTopic(id: "scripts", title: "Scripts", symbol: "text.badge.checkmark", sections: [
            HelpSection(paragraphs: [
                "Run Script… (toolbar) runs a short list of steps against the open device, the way expect scripts do. Use it for repetitive jobs such as logging in, running a set of show commands, or confirming a prompt before the next step.",
                "The script runs only while connected. The status bar shows the current line. It stops at the first problem and tells you which line failed.",
            ]),
            HelpSection(heading: "Commands", rows: [
                .init(term: "send TEXT", detail: "Sends TEXT followed by the line ending from Settings. Use \\r, \\n and \\t for exact control characters."),
                .init(term: "expect TEXT", detail: "Waits until TEXT appears in the output. Matching ignores case. Times out after 10 seconds.", note: "Stops on timeout"),
                .init(term: "expect TEXT timeout N", detail: "Same, with N seconds as the limit, for slow steps such as a reboot."),
                .init(term: "wait MS", detail: "Pauses for MS milliseconds."),
                .init(term: "break", detail: "Sends a BREAK condition, like the toolbar button."),
                .init(term: "# comment", detail: "Lines starting with # are ignored."),
            ]),
            HelpSection(heading: "Example", paragraphs: [
                "`expect Username:`  ·  `send admin`  ·  `expect Password:`  ·  `send secret`  ·  `expect CORE#`  ·  `send show version`",
                "Replace the password with a real one only in a script you keep on this Mac. Scripts are not saved by the app; copy them into the Run Script window when you need them.",
            ]),
        ]),

        HelpTopic(id: "hex", title: "Hex View and Send Bar", symbol: "number", sections: [
            HelpSection(paragraphs: [
                "Hex shows every byte received in hexadecimal. Use it to check what the device really sends: line endings, control codes, and bytes the terminal would hide.",
                "The send bar below the output appears only in Hex view.",
            ]),
            HelpSection(heading: "Send bar", rows: [
                .init(term: "Send text or command…", detail: "Type and press Return or Send. Each line goes out as typed, followed by the line ending set in Settings."),
                .init(term: "Hex checkbox", detail: "Interprets the field as hex bytes, for example `41 0D 0A` sends A, CR, LF.", note: "Off by default"),
                .init(term: "Previous / Next Command", detail: "Walks back and forward through the commands you sent in this session."),
                .init(term: "Multi-line paste", detail: "A paste with several lines opens a preview. Each line is sent as typed, so review the list before you confirm."),
            ]),
        ]),

        HelpTopic(id: "settings", title: "Serial Settings", symbol: "slider.horizontal.3", sections: [
            HelpSection(paragraphs: [
                "Settings (gear icon in the toolbar) controls how the port talks. Save the settings with Save as Profile to reuse them later.",
            ]),
            HelpSection(heading: "Port settings", rows: [
                .init(term: "Baud rate", detail: "Speed of the link. Must match the device exactly.", note: "9600 by default"),
                .init(term: "Data bits", detail: "Bits per character, 5 to 8.", note: "8 by default"),
                .init(term: "Parity", detail: "None, Even, or Odd.", note: "None by default"),
                .init(term: "Stop bits", detail: "1 or 2.", note: "1 by default"),
                .init(term: "Flow control", detail: "None, RTS/CTS (hardware), or XON/XOFF (software). Use a setting only if the device requires it."),
                .init(term: "Delay between lines", detail: "Pause, in milliseconds, between lines of a multi-line block. Use it for devices that drop characters when they receive too much at once.", note: "0 ms by default"),
            ]),
            HelpSection(heading: "Behavior", rows: [
                .init(term: "Line ending", detail: "What Return sends from the Send bar: CR, LF, or CRLF. Most consoles want CR."),
                .init(term: "Local echo", detail: "Displays what you type on screen. Use it only when the device does not echo characters itself."),
                .init(term: "Encoding", detail: "UTF-8, ASCII, or Latin-1, for text display and captures."),
                .init(term: "Terminal type", detail: "VT100 (default) or xterm-256color. Tells the emulator which control sequences to honor."),
                .init(term: "Scrollback", detail: "How many lines of history the terminal keeps."),
            ]),
            HelpSection(heading: "Privacy", rows: [
                .init(term: "Redact sensitive data", detail: "Masks password-like text in captures. It does not hide what the terminal shows on screen."),
            ]),
        ]),

        HelpTopic(id: "signals", title: "Signals: CTS, DSR, DCD, RTS, DTR", symbol: "waveform", sections: [
            HelpSection(paragraphs: [
                "Serial ports have control lines that the device uses to say whether it is ready. MacTermX shows the three inputs while connected:",
            ]),
            HelpSection(heading: "Indicators (bottom bar)", rows: [
                .init(term: "CTS", detail: "Clear To Send. The device says it can receive. Green means active."),
                .init(term: "DSR", detail: "Data Set Ready. The device is powered and ready."),
                .init(term: "DCD", detail: "Data Carrier Detect. Usually used by modems. Many console cables do not wire it, so it stays gray."),
            ]),
            HelpSection(heading: "Manual RTS and DTR", paragraphs: [
                "In Settings you can set RTS and DTR outputs by hand. Some devices need DTR raised before they send anything; leave these alone unless the device’s documentation says otherwise.",
            ]),
        ]),

        HelpTopic(id: "macros", title: "Quick Commands", symbol: "bolt", sections: [
            HelpSection(paragraphs: [
                "Quick Commands (⚡ in the toolbar) are saved buttons for commands you send often. Each one appears as a button under the terminal while the session is connected.",
            ]),
            HelpSection(heading: "Behavior", rows: [
                .init(term: "Send", detail: "Click a button to send its text to the device."),
                .init(term: "Dangerous commands", detail: "A command marked as dangerous asks for confirmation before it is sent. Use this for anything that reboots or erases a device."),
                .init(term: "Per device", detail: "Quick Commands are stored per port, so each device keeps its own set."),
            ]),
        ]),

        HelpTopic(id: "capture", title: "Capture to File", symbol: "record.circle", sections: [
            HelpSection(paragraphs: [
                "Capture writes everything the device sends to a file while it runs. Use it to keep a record of a session, for example the output of a configuration dump or a boot sequence.",
            ]),
            HelpSection(heading: "Formats", rows: [
                .init(term: "Plain text (.txt)", detail: "Readable text, one line per line from the device."),
                .init(term: "Plain text, timestamped", detail: "Same text, with a [HH:mm:ss.SSS] time at the start of each line. Use it to line up events with the times you saw them."),
                .init(term: "JSON Lines (.jsonl)", detail: "One JSON record per chunk with a timestamp. Use it for scripts and log analysis."),
                .init(term: "Binary raw (.bin)", detail: "The exact bytes, untouched. Use it when the data is not text."),
            ]),
            HelpSection(heading: "File names", paragraphs: [
                "The save dialog suggests the port name and the date and time, such as `usbserial-A6036MXB-20261208-161500.txt`, so captures from different sessions do not overwrite each other.",
            ]),
            HelpSection(heading: "Integrity", paragraphs: [
                "When a capture stops, MacTermX computes its SHA-256 hash. The button tooltip shows the last hash, so you can verify the file later with `shasum -a 256`.",
            ]),
        ]),

        HelpTopic(id: "transfer", title: "File Transfer", symbol: "arrow.up.arrow.down.circle", sections: [
            HelpSection(paragraphs: [
                "Transfer Files (⇅ in the toolbar) sends and receives files with the device over the serial link. It works only while connected, and the device must be waiting for the same protocol on its side.",
            ]),
            HelpSection(heading: "Protocols", rows: [
                .init(term: "XMODEM", detail: "Checksum, CRC, or 1K blocks. Simple and widely supported, but slow."),
                .init(term: "YMODEM", detail: "Adds file names and sizes to XMODEM, and can send several files in one go."),
                .init(term: "ZMODEM", detail: "Fast, with resume and automatic recovery from line errors. The usual choice when both sides support it."),
            ]),
            HelpSection(heading: "Tips", paragraphs: [
                "Do not close the tab or disconnect during a transfer. The tab warns you, and a cut transfer leaves a partial file on the device.",
                "Serial transfers are slow at 9600 baud. Raise the baud rate on both sides only if the device supports it.",
            ]),
        ]),

        HelpTopic(id: "profiles", title: "Profiles and Environments", symbol: "tray.full", sections: [
            HelpSection(paragraphs: [
                "A profile stores a port’s settings under a name. Profiles appear in the Profiles tab and can be exported to a file or imported from one.",
            ]),
            HelpSection(heading: "Folders", paragraphs: [
                "Right-click a profile → Move to Folder… to group profiles, for example by site or by customer. Profiles without a folder appear under Unfiled.",
            ]),
            HelpSection(heading: "Matching", paragraphs: [
                "A profile is matched to a device by its USB vendor and product ID, not by its path. Plugging the same adapter into a different USB port keeps the match, because macOS can give the adapter a different path (for example /dev/cu.usbserial-…) each time.",
            ]),
            HelpSection(heading: "Environments", rows: [
                .init(term: "Normal", detail: "Default environment, no warning bar."),
                .init(term: "Production", detail: "Shows a red PRODUCTION bar above the session. Use it for live equipment, so you remember that a wrong command has real effects."),
            ]),
        ]),

        HelpTopic(id: "switch", title: "Network Switches", symbol: "network", sections: [
            HelpSection(paragraphs: [
                "The most common use is the console port of a managed switch, for example an HP ProCurve, through a USB-to-RJ45 RS-232 adapter. Note that RJ45 console ports use RS-232 voltage levels; connect them only to a serial adapter, never to a TTL device.",
            ]),
            HelpSection(heading: "Starting a console session", rows: [
                .init(term: "Settings", detail: "9600 baud, 8 data bits, no parity, 1 stop bit, no flow control (the defaults)."),
                .init(term: "Boot", detail: "At power-on, the switch prints its startup messages and then asks you to press Enter twice to confirm the speed."),
                .init(term: "Login", detail: "Enter the username and password at the Username prompt."),
                .init(term: "Prompt", detail: "After login you get a prompt such as CORE>. Type `enable` for CORE#, and `configure` for configuration mode."),
            ]),
            HelpSection(heading: "Paging", paragraphs: [
                "Long output stops at “-- MORE --”. MacTermX sends the switch the rows that fit on screen, so pages fill the window. See Terminal View for details.",
            ]),
        ]),

        HelpTopic(id: "troubleshooting", title: "Troubleshooting", symbol: "stethoscope", sections: [
            HelpSection(heading: "No ports listed", rows: [
                .init(term: "Adapter not recognized", detail: "Check the cable and try another USB port. Press Refresh. Look at System Information → USB to confirm macOS sees the adapter."),
                .init(term: "Driver missing", detail: "Some adapters need a vendor driver. The FTDI adapters used with MacTermX work with Apple’s built-in driver."),
            ]),
            HelpSection(heading: "Connected but no text", rows: [
                .init(term: "Wrong baud rate", detail: "Mismatched speed looks like garbage or nothing. Try the device’s own speed; many devices default to 9600 or 115200."),
                .init(term: "Wrong flow control", detail: "If the device stops mid-output, try XON/XOFF or RTS/CTS as the device requires."),
                .init(term: "Cable wiring", detail: "On a switch console cable, RJ45 pins are: 1 CTS, 2 DSR, 3 RX, 4 GND, 5 GND, 6 TX, 7 DTR, 8 RTS. DCD is not wired. Check the device’s manual for its own pinout."),
            ]),
            HelpSection(heading: "Garbled text", rows: [
                .init(term: "Wrong data bits or parity", detail: "Set them to match the device. Most consoles use 8N1."),
                .init(term: "Encoding", detail: "Switch Encoding to ASCII or Latin-1 if accented characters show up as symbols."),
            ]),
            HelpSection(heading: "Router stuck at ROM monitor", paragraphs: [
                "Toolbar → Send Break holds the line low for about 300 ms, which is how routers are asked to stop booting and show the ROM monitor. Some adapters or USB hubs do not pass BREAK; if nothing changes, try the adapter connected directly to the Mac.",
            ]),
            HelpSection(heading: "Port busy", paragraphs: [
                "Only one program can hold a serial port. If Connect fails, close other terminal apps, and check that no leftover `cat` or `screen` process still has the port open.",
            ]),
            HelpSection(heading: "Reporting a problem", paragraphs: [
                "Toolbar → Export Diagnostics… creates a text report with the app state and session details. Attach it when you report a problem.",
            ]),
        ]),

        HelpTopic(id: "shortcuts", title: "Keyboard and Menus", symbol: "keyboard", sections: [
            HelpSection(heading: "Shortcuts", rows: [
                .init(term: "⌘,", detail: "Open app preferences (default baud rate, console theme, and other defaults for new sessions)."),
            ]),
            HelpSection(heading: "Help menu", rows: [
                .init(term: "MacTermX Help", detail: "This window."),
                .init(term: "MacTermX Help on GitHub", detail: "Opens the project page on GitHub."),
            ]),
        ]),
    ]
}
