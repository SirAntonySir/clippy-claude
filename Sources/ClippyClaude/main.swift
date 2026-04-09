import AppKit

class AppDelegate: NSObject, NSApplicationDelegate {
    var window: ClippyWindow!
    var statusItem: NSStatusItem!
    var animationEngine: AnimationEngine!
    var httpServer: ClippyHttpServer!
    var debugLogWindow: DebugLogWindow?

    /// Tracks the last animation picked per event key to avoid consecutive repeats.
    private var lastAnimationForKey: [String: String] = [:]

    /// Pick a random animation from the pool, avoiding the one last used for this key.
    private func pickAnimation(_ pool: [String], forKey key: String) -> String {
        let last = lastAnimationForKey[key]
        let candidates = pool.count > 1 ? pool.filter { $0 != last } : pool
        let pick = candidates.randomElement()!
        lastAnimationForKey[key] = pick
        return pick
    }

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
        menu.addItem(withTitle: "Debug Log", action: #selector(menuToggleDebugLog(_:)), keyEquivalent: "d")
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

    @objc private func menuToggleDebugLog(_ sender: NSMenuItem) {
        if let win = debugLogWindow, win.isVisible {
            win.close()
            sender.state = .off
        } else {
            if debugLogWindow == nil { debugLogWindow = DebugLogWindow() }
            debugLogWindow!.makeKeyAndOrderFront(nil)
            sender.state = .on
        }
    }

    @objc private func menuQuit() {
        animationEngine.transition(to: "Hide", .cut)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NSApp.terminate(nil)
        }
    }

    // MARK: - Claude Code event handling

    private func handleEvent(_ event: ClaudeEvent) {
        debugLogWindow?.log(event)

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
            let anim = pickAnimation(["GetAttention", "Alert", "Wave", "Congratulate"], forKey: "notification")
            animationEngine.transition(to: anim, .blend)
            window.showSpeech(event.message ?? "Hey! Look at this!")
        case "user_prompt":
            animationEngine.stopLooping()
            let anim = pickAnimation(["Thinking", "Greeting", "Hearing_1", "SendMail", "Wave"], forKey: "user_prompt")
            animationEngine.transition(to: anim, .blend, loop: true)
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

        let (key, pool, speech): (String, [String], String) = {
            if tool.contains("bash") {
                return ("bash", ["Processing", "GetTechy", "Writing"], "Running a command\u{2026}")
            }
            if tool.contains("read") {
                return ("read", ["Searching", "LookDown", "LookDownLeft", "LookDownRight", "LookLeft"], "Reading a file\u{2026}")
            }
            if tool.contains("glob") {
                return ("glob", ["LookDown", "LookDownLeft", "LookDownRight", "Searching"], "Finding files\u{2026}")
            }
            if tool.contains("grep") {
                return ("grep", ["Searching", "LookDown", "LookLeft", "LookRight"], "Searching code\u{2026}")
            }
            if tool.contains("edit") {
                return ("edit", ["GetTechy", "Writing", "GetArtsy"], "Editing code\u{2026}")
            }
            if tool.contains("write") {
                return ("write", ["Save", "Writing", "GetTechy"], "Writing a file\u{2026}")
            }
            if tool.contains("websearch") {
                return ("websearch", ["Searching", "CheckingSomething", "LookUpLeft", "LookUpRight"], "Searching the web\u{2026}")
            }
            if tool.contains("webfetch") || tool.contains("web_fetch") {
                return ("webfetch", ["LookRight", "LookLeft", "LookUp", "Searching"], "Fetching a page\u{2026}")
            }
            if tool.contains("agent") {
                return ("agent", ["GetTechy", "GetWizardy", "Processing"], "Calling for backup\u{2026}")
            }
            if tool.contains("task") || tool.contains("todo") {
                return ("task", ["CheckingSomething", "Explain", "LookDown"], "Checking tasks\u{2026}")
            }
            if tool.contains("skill") {
                return ("skill", ["GetWizardy", "GetArtsy", "GetTechy"], "Using a skill\u{2026}")
            }
            if tool.contains("notebook") {
                return ("notebook", ["GetArtsy", "Writing", "GetTechy"], "Working in a notebook\u{2026}")
            }
            if tool.contains("lsp") {
                return ("lsp", ["Explain", "CheckingSomething", "Searching"], "Analyzing code\u{2026}")
            }
            if tool.contains("mail") || tool.contains("gmail") || tool.contains("slack") || tool.contains("send") {
                return ("mail", ["SendMail", "Greeting", "Wave"], "Sending a message\u{2026}")
            }
            if tool.contains("print") || tool.contains("pdf") {
                return ("print", ["Print", "Save", "Writing"], "Preparing output\u{2026}")
            }
            if tool.contains("delete") || tool.contains("remove") || tool.contains("clean") {
                return ("delete", ["EmptyTrash", "GestureDown", "Alert"], "Cleaning up\u{2026}")
            }
            if tool.contains("cron") || tool.contains("schedule") {
                return ("cron", ["Alert", "CheckingSomething", "Processing"], "Setting a schedule\u{2026}")
            }
            if tool.contains("ask") || tool.contains("question") {
                return ("ask", ["Hearing_1", "Greeting", "Wave"], "Listening\u{2026}")
            }
            if tool.contains("gesture") || tool.contains("point") {
                return ("gesture", ["GestureRight", "GestureLeft", "GestureUp", "GestureDown"], "")
            }
            return ("fallback", ["Thinking", "Explain", "CheckingSomething"], "Using \(event.tool ?? "a tool")\u{2026}")
        }()

        let anim = pickAnimation(pool, forKey: "pre_\(key)")
        animationEngine.transition(to: anim, .blend, loop: true)
        if !speech.isEmpty { window.showSpeech(speech) }
    }

    // MARK: - Stop reason mapping

    private func handleStop(_ event: ClaudeEvent) {
        switch event.reason ?? "" {
        case "end_turn":
            let anim = pickAnimation(["GetAttention", "Congratulate", "Wave", "GoodBye"], forKey: "stop_end")
            animationEngine.transition(to: anim, .blend)
            window.showSpeech("I need your attention!")
        case "tool_use":
            let anim = pickAnimation(["CheckingSomething", "Thinking"], forKey: "stop_tool")
            animationEngine.transition(to: anim, .queue)
        case "max_tokens":
            animationEngine.transition(to: "Alert", .cut)
            window.showSpeech("Ran out of space!")
        default:
            let anim = pickAnimation(["Wave", "GoodBye", "Greeting"], forKey: "stop_default")
            animationEngine.transition(to: anim, .blend)
        }
    }
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
