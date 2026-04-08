import AppKit

class AppDelegate: NSObject, NSApplicationDelegate {
    var window: ClippyWindow!
    var statusItem: NSStatusItem!
    var animationEngine: AnimationEngine!
    var httpServer: ClippyHttpServer!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        AuthToken.generate()

        animationEngine = AnimationEngine()

        window = ClippyWindow(animationEngine: animationEngine)
        window.orderFront(nil)

        setupStatusItem()

        httpServer = ClippyHttpServer { [weak self] event in
            DispatchQueue.main.async {
                self?.handleEvent(event)
            }
        }
        httpServer.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        httpServer?.stop()
        AuthToken.cleanup()
    }

    // MARK: - Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "paperclip", accessibilityDescription: "Clippy")
        }

        let menu = NSMenu()
        menu.addItem(withTitle: "Wave", action: #selector(menuAnim(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Greeting", action: #selector(menuAnim(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Thinking", action: #selector(menuAnim(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "GetWizardy", action: #selector(menuAnim(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "GetArtsy", action: #selector(menuAnim(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "GetTechy", action: #selector(menuAnim(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Congratulate", action: #selector(menuAnim(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Reset Position", action: #selector(menuResetPosition), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(menuQuit), keyEquivalent: "q")

        for item in menu.items where item.action != nil {
            item.target = self
        }

        statusItem.menu = menu
    }

    @objc private func menuAnim(_ sender: NSMenuItem) {
        animationEngine.transition(to: sender.title, .blend)
    }

    @objc private func menuResetPosition() {
        guard let screen = NSScreen.main else { return }
        let x = screen.visibleFrame.maxX - ClippyWindow.windowWidth - 40
        let y = screen.visibleFrame.minY + 40
        window.setFrameOrigin(NSPoint(x: x, y: y))
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    // MARK: - Claude Code event handling

    private func handleEvent(_ event: ClaudeEvent) {
        if let tty = event.tty, !tty.isEmpty {
            TerminalFocus.current = TerminalFocus.Info(tty: tty, termApp: event.termApp ?? "")
        }

        animationEngine.resetIdleSpeechTimer()

        switch event.type {
        case "pre_tool":
            handlePreTool(event)
        case "post_tool":
            animationEngine.stopLooping()
            animationEngine.transition(to: "Idle1_1", .queue)
        case "stop":
            animationEngine.stopLooping()
            handleStop(event)
        case "notification":
            animationEngine.stopLooping()
            animationEngine.transition(to: "GetAttention", .blend)
            window.showSpeech(event.message ?? "Hey! Look at this!")
        case "user_prompt":
            animationEngine.stopLooping()
            animationEngine.transition(to: "Thinking", .blend, loop: true)
            window.showSpeech("Let me think\u{2026}")
        case "animation":
            animationEngine.stopLooping()
            animationEngine.transition(to: event.name ?? "Wave", .blend)
        default:
            animationEngine.transition(to: "Thinking", .blend)
        }
    }

    // MARK: - Pre-tool mapping

    private func handlePreTool(_ event: ClaudeEvent) {
        let tool = (event.tool ?? "").lowercased()

        // Bash / shell commands
        if tool.contains("bash") {
            animationEngine.transition(to: "Processing", .blend, loop: true)
            window.showSpeech("Running a command\u{2026}")
            return
        }

        // Reading files
        if tool.contains("read") {
            animationEngine.transition(to: "Searching", .blend, loop: true)
            window.showSpeech("Reading a file\u{2026}")
            return
        }

        // Finding files
        if tool.contains("glob") {
            animationEngine.transition(to: "LookDown", .blend, loop: true)
            window.showSpeech("Finding files\u{2026}")
            return
        }

        // Searching code
        if tool.contains("grep") {
            animationEngine.transition(to: "Searching", .blend, loop: true)
            window.showSpeech("Searching code\u{2026}")
            return
        }

        // Editing files
        if tool.contains("edit") {
            animationEngine.transition(to: "GetTechy", .blend, loop: true)
            window.showSpeech("Editing code\u{2026}")
            return
        }

        // Writing new files
        if tool.contains("write") {
            animationEngine.transition(to: "Save", .blend, loop: true)
            window.showSpeech("Writing a file\u{2026}")
            return
        }

        // Web search
        if tool.contains("websearch") {
            animationEngine.transition(to: "LookUp", .blend, loop: true)
            window.showSpeech("Searching the web\u{2026}")
            return
        }

        // Web fetch
        if tool.contains("webfetch") || tool.contains("web_fetch") {
            animationEngine.transition(to: "LookRight", .blend, loop: true)
            window.showSpeech("Fetching a page\u{2026}")
            return
        }

        // Spawning sub-agents
        if tool.contains("agent") {
            animationEngine.transition(to: "GetTechy", .blend, loop: true)
            window.showSpeech("Calling for backup\u{2026}")
            return
        }

        // Task management
        if tool.contains("task") || tool.contains("todo") {
            animationEngine.transition(to: "CheckingSomething", .blend, loop: true)
            window.showSpeech("Checking tasks\u{2026}")
            return
        }

        // Skills / slash commands
        if tool.contains("skill") {
            animationEngine.transition(to: "GetWizardy", .blend, loop: true)
            window.showSpeech("Using a skill\u{2026}")
            return
        }

        // Notebook editing
        if tool.contains("notebook") {
            animationEngine.transition(to: "GetArtsy", .blend, loop: true)
            window.showSpeech("Working in a notebook\u{2026}")
            return
        }

        // LSP / code intelligence
        if tool.contains("lsp") {
            animationEngine.transition(to: "Explain", .blend, loop: true)
            window.showSpeech("Analyzing code\u{2026}")
            return
        }

        // Email / messaging MCP tools
        if tool.contains("mail") || tool.contains("gmail") || tool.contains("slack") || tool.contains("send") {
            animationEngine.transition(to: "SendMail", .blend, loop: true)
            window.showSpeech("Sending a message\u{2026}")
            return
        }

        // Print / output tools
        if tool.contains("print") || tool.contains("pdf") {
            animationEngine.transition(to: "Print", .blend, loop: true)
            window.showSpeech("Preparing output\u{2026}")
            return
        }

        // Delete / trash / clean operations
        if tool.contains("delete") || tool.contains("remove") || tool.contains("clean") {
            animationEngine.transition(to: "EmptyTrash", .blend, loop: true)
            window.showSpeech("Cleaning up\u{2026}")
            return
        }

        // Cron / scheduled tasks
        if tool.contains("cron") || tool.contains("schedule") {
            animationEngine.transition(to: "Alert", .blend, loop: true)
            window.showSpeech("Setting a schedule\u{2026}")
            return
        }

        // Hearing / listening (e.g. AskUserQuestion)
        if tool.contains("ask") || tool.contains("question") {
            animationEngine.transition(to: "Hearing_1", .blend, loop: true)
            window.showSpeech("Listening\u{2026}")
            return
        }

        // Gesture tools (point at things)
        if tool.contains("gesture") || tool.contains("point") {
            animationEngine.transition(to: "GestureRight", .blend, loop: true)
            return
        }

        // Fallback
        animationEngine.transition(to: "Thinking", .blend, loop: true)
        window.showSpeech("Using \(event.tool ?? "a tool")\u{2026}")
    }

    // MARK: - Stop reason mapping

    private func handleStop(_ event: ClaudeEvent) {
        switch event.reason ?? "" {
        case "end_turn":
            animationEngine.transition(to: "GetAttention", .blend)
            window.showSpeech("I need your attention!")
        case "tool_use":
            // About to call a tool — quick thinking transition
            animationEngine.transition(to: "CheckingSomething", .queue)
        case "max_tokens":
            animationEngine.transition(to: "Alert", .cut)
            window.showSpeech("Ran out of space!")
        default:
            animationEngine.transition(to: "Wave", .blend)
        }
    }
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
