import Foundation

// MARK: - Data model

struct ToolMapping: Codable, Equatable {
    var animations: [String]
    var speech: String
}

struct ClippySettings: Codable {
    var toolMappings: [String: ToolMapping]
    var ttyListenerEnabled: Bool
    var ttyListenerDebounce: Double
    var ttyListenerAnimations: [String]
}

// MARK: - Persistence

enum SettingsManager {
    private static var settingsDir: String {
        NSString("~/.config/clippy-claude").expandingTildeInPath
    }

    private static var settingsPath: String {
        (settingsDir as NSString).appendingPathComponent("settings.json")
    }

    static func defaults() -> ClippySettings {
        ClippySettings(
            toolMappings: [
                // Tools — processing
                "bash":      ToolMapping(animations: ["Processing", "GetTechy", "Thinking", "Save"], speech: "Running a command\u{2026}"),
                "edit":      ToolMapping(animations: ["GetTechy", "GetArtsy", "IdleHeadScratch", "Print", "Save"], speech: "Editing code\u{2026}"),
                "write":     ToolMapping(animations: ["Save", "Print"], speech: "Writing a file\u{2026}"),
                "agent":     ToolMapping(animations: ["Processing", "GetTechy", "GetArtsy", "Thinking"], speech: "Calling for backup\u{2026}"),
                "skill":     ToolMapping(animations: ["GetTechy", "GetArtsy", "Processing"], speech: "Using a skill\u{2026}"),
                "notebook":  ToolMapping(animations: ["GetArtsy", "Writing", "GetTechy"], speech: "Working in a notebook\u{2026}"),
                "print":     ToolMapping(animations: ["Print", "Save"], speech: "Preparing output\u{2026}"),
                "cron":      ToolMapping(animations: ["CheckingSomething", "Processing"], speech: "Setting a schedule\u{2026}"),
                // Tools — search
                "read":      ToolMapping(animations: ["CheckingSomething"], speech: "Reading a file\u{2026}"),
                "glob":      ToolMapping(animations: ["Searching", "CheckingSomething"], speech: "Finding files\u{2026}"),
                "grep":      ToolMapping(animations: ["Searching", "CheckingSomething"], speech: "Searching code\u{2026}"),
                "websearch": ToolMapping(animations: ["Searching"], speech: "Searching the web\u{2026}"),
                "webfetch":  ToolMapping(animations: ["CheckingSomething"], speech: "Fetching a page\u{2026}"),
                "lsp":       ToolMapping(animations: ["Searching", "CheckingSomething", "Explain"], speech: "Analyzing code\u{2026}"),
                "task":      ToolMapping(animations: ["CheckingSomething", "Explain"], speech: "Checking tasks\u{2026}"),
                // Tools — specific
                "mail":      ToolMapping(animations: ["SendMail"], speech: "Sending a message\u{2026}"),
                "delete":    ToolMapping(animations: ["EmptyTrash", "GetAttention"], speech: "Cleaning up\u{2026}"),
                "ask":       ToolMapping(animations: ["Hearing_1", "Wave"], speech: "Listening\u{2026}"),
                "gesture":   ToolMapping(animations: ["GestureRight", "GestureLeft", "GestureUp", "GestureDown"], speech: ""),
                "fallback":  ToolMapping(animations: ["Thinking", "Explain", "CheckingSomething"], speech: "Using {tool}\u{2026}"),
                // Events
                "notification":    ToolMapping(animations: ["Wave", "GetAttention"], speech: "{message}"),
                "user_prompt":     ToolMapping(animations: ["SendMail"], speech: "Got it! Let me think\u{2026}"),
                "stop_end_turn":   ToolMapping(animations: ["Congratulate", "GetAttention"], speech: "Done!"),
                "stop_tool_use":   ToolMapping(animations: ["CheckingSomething", "Thinking"], speech: ""),
                "stop_max_tokens": ToolMapping(animations: ["GetAttention"], speech: "Ran out of space!"),
                "stop_default":    ToolMapping(animations: ["Congratulate", "Wave"], speech: ""),
                // TTY
                "tty_typing":      ToolMapping(animations: ["Hearing_1", "Writing"], speech: ""),
            ],
            ttyListenerEnabled: false,
            ttyListenerDebounce: 3.0,
            ttyListenerAnimations: ["Hearing_1"]
        )
    }

    /// Ordered list of keys for display in the settings UI.
    /// Empty strings are section separators.
    static let toolKeyOrder: [String] = [
        "bash", "edit", "write", "agent", "skill",
        "notebook", "print", "cron",
        "read", "glob", "grep", "websearch", "webfetch",
        "lsp", "task",
        "mail", "delete", "ask", "gesture", "fallback",
        "",
        "notification", "user_prompt",
        "stop_end_turn", "stop_tool_use", "stop_max_tokens", "stop_default",
        "",
        "tty_typing",
    ]

    static func load(validAnimations: Set<String>) -> ClippySettings {
        let defs = defaults()
        guard FileManager.default.fileExists(atPath: settingsPath),
              let data = try? Data(contentsOf: URL(fileURLWithPath: settingsPath)),
              var loaded = try? JSONDecoder().decode(ClippySettings.self, from: data)
        else {
            return defs
        }

        // Merge: ensure all default keys exist, strip invalid animation names
        for (key, defMapping) in defs.toolMappings {
            if loaded.toolMappings[key] == nil {
                loaded.toolMappings[key] = defMapping
            } else {
                loaded.toolMappings[key]!.animations = loaded.toolMappings[key]!.animations.filter {
                    validAnimations.contains($0)
                }
                if loaded.toolMappings[key]!.animations.isEmpty {
                    loaded.toolMappings[key]!.animations = defMapping.animations
                }
            }
        }

        return loaded
    }

    static func save(_ settings: ClippySettings) {
        let fm = FileManager.default
        if !fm.fileExists(atPath: settingsDir) {
            do {
                try fm.createDirectory(atPath: settingsDir, withIntermediateDirectories: true)
            } catch {
                print("[clippy] Failed to create settings directory: \(error)")
                return
            }
        }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(settings)
            try data.write(to: URL(fileURLWithPath: settingsPath), options: .atomic)
        } catch {
            print("[clippy] Failed to save settings: \(error)")
        }
    }
}
