import Foundation

/// A small expect-style script runner. One command per line:
///
///     # comments start with #
///     expect CORE#                 waits for text (default timeout 10 s)
///     expect Username: timeout 30  same, with a custom timeout in seconds
///     send show version            sends the text plus the line ending
///     wait 500                     pauses for milliseconds
///     break                        sends a BREAK condition
///
/// `send` understands \r, \n and \t escapes so a script can send exact bytes.
/// The script stops at the first `expect` that times out.
extension ConnectionViewModel {
    func runScript(_ script: String) async {
        guard state == .connected, !isRunningScript else { return }
        isRunningScript = true
        expectBuffer = ""
        defer {
            isRunningScript = false
            expectBuffer = ""
        }

        let lines = script.components(separatedBy: "\n")
        for (index, rawLine) in lines.enumerated() {
            let lineNumber = index + 1
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }

            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true).map(String.init)
            let command = parts[0].lowercased()
            let argument = parts.count > 1 ? parts[1] : ""
            scriptStatus = "Line \(lineNumber): \(command)"

            switch command {
            case "send":
                await sendRaw(Data((Self.unescape(argument) + lineEnding.bytes).utf8))

            case "wait":
                guard let milliseconds = Int(argument.trimmingCharacters(in: .whitespaces)), milliseconds >= 0 else {
                    return fail("Line \(lineNumber): wait needs a number of milliseconds.")
                }
                try? await Task.sleep(nanoseconds: UInt64(milliseconds) * 1_000_000)

            case "break":
                await sendBreak()

            case "expect":
                let (needle, timeout) = Self.parseExpect(argument)
                guard !needle.isEmpty else {
                    return fail("Line \(lineNumber): expect needs some text to wait for.")
                }
                let deadline = Date().addingTimeInterval(timeout)
                while true {
                    if let range = expectBuffer.range(of: needle, options: .caseInsensitive) {
                        // Consume what matched so the next expect looks only at new output.
                        expectBuffer = String(expectBuffer[range.upperBound...])
                        break
                    }
                    if Date() >= deadline {
                        return fail("Line \(lineNumber): timed out after \(Int(timeout)) s waiting for “\(needle)”.")
                    }
                    if state != .connected {
                        return fail("Line \(lineNumber): the port closed while waiting for “\(needle)”.")
                    }
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }

            default:
                return fail("Line \(lineNumber): unknown command “\(command)”.")
            }
        }
        scriptStatus = "Script finished"
        lastError = nil
    }

    private func fail(_ message: String) {
        scriptStatus = nil
        lastError = "Script stopped. \(message)"
    }

    /// Splits `expect TEXT [timeout N]` into the text to match and the timeout.
    static func parseExpect(_ argument: String) -> (needle: String, timeout: TimeInterval) {
        if let range = argument.range(of: " timeout ", options: .backwards),
           let seconds = Double(argument[range.upperBound...].trimmingCharacters(in: .whitespaces)) {
            return (String(argument[..<range.lowerBound]), seconds)
        }
        return (argument, 10)
    }

    /// Replaces \r, \n, \t and \\ escape sequences in a script argument.
    static func unescape(_ text: String) -> String {
        var result = ""
        var iterator = text.makeIterator()
        while let character = iterator.next() {
            guard character == "\\" else {
                result.append(character)
                continue
            }
            switch iterator.next() {
            case "r": result.append("\r")
            case "n": result.append("\n")
            case "t": result.append("\t")
            case "\\": result.append("\\")
            case let other?: result.append("\\"); result.append(other)
            case nil: result.append("\\")
            }
        }
        return result
    }
}
