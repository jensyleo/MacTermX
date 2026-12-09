# MacTermX

A native macOS serial terminal, built from scratch as a modern successor to
the workflow of classic serial terminal apps (ZTerm-style): connect to
equipment over a serial port, watch and log the session, automate repeat
tasks safely, and transfer files with XMODEM/YMODEM/ZMODEM when the device
requires it.

MacTermX shares no code, resources, or binaries with any prior serial
terminal application. It is a clean-room implementation targeting network
engineers, OT/ICS operators, embedded developers, electronics labs, and
legacy-device support.

![Main window: live port discovery and saved profiles](Screenshots/main-window.png)

![Console: connected to a real FTDI adapter, with command history and hex view](Screenshots/console.png)

![Port Settings: line settings, flow control, and live signal status](Screenshots/port-settings.png)

## Status

Apple Silicon, macOS 13+. Tested against real hardware: an HP ProCurve
J9726A switch over a USB-to-RS-232 adapter (FTDI). Verified there: port
discovery, connecting, boot-screen rendering, login, the pager sync
(`terminal length`), alert banners, and running an expect-style script.

Not yet verified on hardware: sending BREAK during device boot, automatic
reconnection after the port is unplugged and plugged back in, keyword
highlighting and the find bar in the live UI, folder grouping of profiles,
and the timestamped capture file contents. ZMODEM is also unverified
against `lrzsz` interoperability.

### Features

- **Ports and sessions:** port discovery with hot-plug; double-click a port
  to connect, right-click for a context menu. Multiple session tabs,
  de-duplicated by port. Closing a tab mid-transfer asks for confirmation.
- **Serial settings:** full line and flow-control panel (baud, data bits,
  parity, stop bits, RTS/CTS, DTR/RTS, XON/XOFF), with a configurable
  line-send delay (0–5000 ms).
- **Console:** text and hex views, send as text or hex, local echo,
  configurable line ending, pause, and buffer search (⌘F).
- **Alerts:** a banner and sound when an alert word arrives (for example
  `Username:`, `error`, or `link down`). Words are configurable under
  Settings → Terminal Helpers; a built-in recommended list is applied by
  default.
- **Keyword highlight:** configurable words shown in yellow in the
  terminal. Captures and the hex view keep the raw bytes.
- **Scripts:** expect-style runner with `send`, `expect TEXT [timeout N]`,
  `wait MS`, and `break` commands.
- **BREAK:** sends a serial BREAK, for example to enter a router's ROM
  monitor.
- **Auto-reconnect:** optional. When a port that was connected disappears,
  MacTermX waits and reconnects when it returns.
- **Profiles:** saved connection profiles with USB-identity matching (not
  by port path), folders, duplicate, and JSON export/import.
- **Capture:** log received data to a file in plain text, timestamped plain
  text (one `[HH:mm:ss.SSS]` prefix per line), JSONL, or raw binary, with a
  SHA-256 hash written next to the file.
- **Quick commands:** per-device macros with `{date}`, `{time}`, and
  `{profile}` variables, and a confirmation gate for commands marked
  dangerous.
- **File transfer:** XMODEM (checksum/CRC/1K), YMODEM (batch), and a
  simplified stop-and-wait ZMODEM.
- **Terminal text:** font family, size, and text and background colors,
  under Settings → Terminal Text. Applies to open sessions right away.
- **Help:** a searchable in-app help window (⌘?) covering every feature above.
- **Diagnostics:** version, OS, architecture, and a sanitized serial
  config. No session content by default.
- **Safety:** a persistent "PRODUCTION" banner and a multi-line paste
  preview.
- **Software flow control:** XON/XOFF is implemented at the byte-stream
  level (see `XonXoffFlowController`).
- **Localization:** Spanish (`Localizable.xcstrings`) alongside English,
  for most UI strings. Strings built by interpolation do not localize yet.
- **Accessibility:** VoiceOver-visible session tabs and spoken state for
  the CTS/DSR/DCD indicators. A full audit has not been done.

Known gaps: terminal parsing runs on the main actor (only redraw is
batched to about 60 Hz, see `TerminalEngine.scheduleUpdate()`), which is
unverified under sustained high-baud-rate throughput.

## Scope

In scope: serial port discovery and configuration, an ANSI/VT terminal
console, session profiles, capture and logging, safe macros, scripts, and
legacy file transfer protocols.

Out of scope: RDP/VNC, VPN tunnels, remote agents, autonomous AI-driven
actions, cloud credential sync, a script marketplace, a custom USB driver,
advanced modem/dial-up support, and centralized fleet management.

## Install

Download `MacTermX-v<version>.dmg` or `MacTermX-v<version>.zip` from the
[latest release](https://github.com/jensyleo/MacTermX/releases/latest).
Both contain the same app.

The app is ad-hoc signed, not notarized. On first launch macOS may say it
cannot verify the developer. Right-click the app and choose **Open**
once, or remove the quarantine flag:

```bash
xattr -dr com.apple.quarantine /Applications/MacTermX.app
```

## Build from source

Requirements: Xcode with the Swift 6 toolchain,
[XcodeGen](https://github.com/yonaskolb/XcodeGen), and the Metal Toolchain
component (`xcodebuild -downloadComponent MetalToolchain`). SwiftTerm ships
Metal shaders for an AppKit renderer that MacTermX does not use, and the
app will not build without the component.

```bash
xcodegen generate
xcodebuild -project MacTermX.xcodeproj -scheme MacTermX -configuration Release \
  -skipPackagePluginValidation build
```

`-skipPackagePluginValidation` is required: SwiftTerm ships a build-info
Swift Package plugin that Xcode refuses to run without interactive
approval. `MacTermX.xcodeproj` is generated and not committed.

Run the core tests with `swift test` from `MacTermXCore/`.

## Contributing

Issues and pull requests are welcome. There is no formal process.

When reporting a bug, include your macOS version, the Mac model, the serial
adapter or device if relevant (vendor and product IDs from the port list
help), the steps to reproduce, and what you expected versus what happened.
Redact device credentials, production configuration, and sensitive capture
content first.

Design principles:

- The UI never opens a device directly. Everything serial goes through
  `SerialTransport` and `SessionCoordinator` in `MacTermXCore`, so it can
  be tested without hardware.
- An `AsyncStream` of transport events has exactly one owner at a time
  (see the doc comments on `TerminalEngine` and
  `SessionCoordinator.beginTransfer()`). A second consumer silently steals
  events.
- Bytes from the wire are untrusted input. Do not assume well-formed
  sequences, complete frames, or valid UTF-8.
- No secrets in profiles, logs, or exported diagnostics by default.

By contributing, you agree your contribution is licensed under GPL-3.0.

## Code of Conduct

Be respectful and assume good faith. Keep disagreements about code, design,
or scope, not about people. No harassment, personal attacks, or
discriminatory language. Report problems through a GitHub issue or a private
message to the repository owner. The maintainer handles violations directly,
up to blocking repeat offenders.

## Security

See [SECURITY.md](SECURITY.md) for how to report a vulnerability.

## Third-Party Licenses

MacTermX is licensed under GPL-3.0 (see `LICENSE`). It links two MIT-licensed
packages. MIT is compatible with GPL-3.0, so the combined binary is
distributed under GPL-3.0 and both MIT notices below travel with it.

| Dependency | License | Copyright | Used for |
|---|---|---|---|
| [ORSSerialPort](https://github.com/armadsen/ORSSerialPort) 2.1.0 | MIT | © 2011–2012 Andrew R. Madsen | Opening, configuring, reading, and writing the serial port, and hot-plug detection |
| [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) 1.20.0 | MIT | © 2019–2026 Miguel de Icaza and others (its parser traces to xterm.js) | The ANSI/VT100 parser and screen buffer (headless core only) |

`swift-argument-parser` (Apache-2.0) is resolved by SwiftPM as a transitive
dependency of SwiftTerm, but it is not compiled into MacTermX.

No GPL alternative exists today for either MIT dependency. For
ORSSerialPort, the only GPL-family candidate, libserialport, is LGPL-3.0 and
has no maintained Swift binding for macOS. For SwiftTerm, a from-scratch
VT100 parser is a security-sensitive project that would need to match its
sequence coverage. Both choices should be revisited if a maintained option
appears, or if a dependency stops working on a future macOS release.

## License

GPL-3.0 (see `LICENSE`).
