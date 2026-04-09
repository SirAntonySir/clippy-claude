import AppKit
import ApplicationServices

class KeyboardListener {
    private var monitor: Any?
    private var lastReactionTime: Date = .distantPast

    /// Timestamps of recent keystrokes within the burst window.
    private var recentKeystrokes: [Date] = []

    /// How many keystrokes within `burstWindow` seconds to count as "typing" (not just pressing enter).
    var burstThreshold: Int = 5
    /// Time window in seconds to count keystrokes in.
    var burstWindow: TimeInterval = 1.0

    var debounceInterval: TimeInterval = 3.0
    var onTypingDetected: (() -> Void)?

    private let terminalBundleIDs: Set<String> = [
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "dev.warp.Warp-Stable",
        "net.kovidgoyal.kitty",
        "org.alacritty",
        "co.zeit.hyper",
        "com.github.wez.wezterm",
        "io.tabby",
    ]

    private let terminalAppNames: Set<String> = [
        "terminal", "iterm", "iterm2", "warp", "kitty",
        "alacritty", "hyper", "wezterm", "tabby",
    ]

    func start() {
        guard monitor == nil else { return }
        guard Self.checkAccessibility() else {
            print("[clippy] Keyboard listener requires Accessibility permission")
            return
        }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKeyEvent(event)
        }
        print("[clippy] Keyboard listener started")
    }

    func stop() {
        if let monitor = monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        print("[clippy] Keyboard listener stopped")
    }

    var isRunning: Bool { monitor != nil }

    /// Check (and optionally prompt for) Accessibility permission.
    @discardableResult
    static func checkAccessibility() -> Bool {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        return AXIsProcessTrustedWithOptions(opts)
    }

    private func handleKeyEvent(_ event: NSEvent) {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return }
        let bundleID = frontApp.bundleIdentifier ?? ""
        let appName = frontApp.localizedName?.lowercased() ?? ""

        let isTerminal = terminalBundleIDs.contains(bundleID)
            || terminalAppNames.contains(where: { appName.contains($0) })
        guard isTerminal else { return }

        // Ignore modifier-only or Cmd+key (shortcuts, not typing)
        guard let chars = event.charactersIgnoringModifiers, !chars.isEmpty else { return }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) { return }

        let now = Date()

        // Prune keystrokes older than the burst window
        recentKeystrokes.removeAll { now.timeIntervalSince($0) > burstWindow }
        recentKeystrokes.append(now)

        // Only trigger if we have enough keystrokes in the window (real typing, not just Enter)
        guard recentKeystrokes.count >= burstThreshold else { return }

        // Debounce — don't fire again too soon after a reaction
        guard now.timeIntervalSince(lastReactionTime) >= debounceInterval else { return }
        lastReactionTime = now
        recentKeystrokes.removeAll()

        DispatchQueue.main.async { [weak self] in
            self?.onTypingDetected?()
        }
    }
}
