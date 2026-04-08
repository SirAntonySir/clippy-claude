import Foundation

enum TerminalFocus {
    struct Info {
        var tty: String = ""
        var termApp: String = ""
    }

    static var current = Info()

    /// Focus the terminal session that last sent a hook event.
    /// Uses AppleScript's `on run argv` to pass tty safely as a positional argument,
    /// avoiding script injection through user-controlled values.
    static func focus() {
        let info = current
        guard !info.termApp.isEmpty else { return }

        var scriptLines: [String]
        var argv: [String] = []

        if info.termApp == "iTerm.app" || info.termApp == "iTerm2" {
            if !info.tty.isEmpty {
                scriptLines = [
                    "on run argv",
                    "  set ttyPath to item 1 of argv",
                    "  tell application \"iTerm2\"",
                    "    activate",
                    "    repeat with aWindow in windows",
                    "      repeat with aTab in tabs of aWindow",
                    "        repeat with aSession in sessions of aTab",
                    "          if tty of aSession is ttyPath then",
                    "            select aTab",
                    "            return",
                    "          end if",
                    "        end repeat",
                    "      end repeat",
                    "    end repeat",
                    "  end tell",
                    "end run",
                ]
                argv = [info.tty]
            } else {
                scriptLines = ["tell application \"iTerm2\" to activate"]
            }
        } else if info.termApp == "Apple_Terminal" {
            if !info.tty.isEmpty {
                scriptLines = [
                    "on run argv",
                    "  set ttyPath to item 1 of argv",
                    "  tell application \"Terminal\"",
                    "    activate",
                    "    repeat with w in windows",
                    "      repeat with t in tabs of w",
                    "        if tty of t is ttyPath then",
                    "          set selected of t to true",
                    "          set index of w to 1",
                    "          return",
                    "        end if",
                    "      end repeat",
                    "    end repeat",
                    "  end tell",
                    "end run",
                ]
                argv = [info.tty]
            } else {
                scriptLines = ["tell application \"Terminal\" to activate"]
            }
        } else {
            // Generic fallback — only allow safe app name characters
            let appName = info.termApp.replacingOccurrences(of: ".app", with: "")
            let allowed = CharacterSet.alphanumerics
                .union(.whitespaces)
                .union(CharacterSet(charactersIn: "-_"))
            guard appName.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return }
            scriptLines = ["tell application \"\(appName)\" to activate"]
        }

        var args: [String] = []
        for line in scriptLines {
            args.append("-e")
            args.append(line)
        }
        if !argv.isEmpty {
            args.append("--")
            args.append(contentsOf: argv)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = args

        do {
            try process.run()
        } catch {
            print("[clippy] Failed to focus terminal: \(error)")
        }
    }
}
