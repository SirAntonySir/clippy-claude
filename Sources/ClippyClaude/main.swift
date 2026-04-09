import AppKit

class AppDelegate: NSObject, NSApplicationDelegate {
    var window: ClippyWindow!
    var statusItem: NSStatusItem!
    var animationEngine: AnimationEngine!
    var httpServer: ClippyHttpServer!
    var debugLogWindow: DebugLogWindow?
    // var dosTerminal: Win98TerminalWindow?  // Temporarily deactivated
    private var settingsWindow: SettingsWindow?
    private var settings: ClippySettings!
    private var keyboardListener: KeyboardListener?

    /// Tracks the last animation picked per event key to avoid consecutive repeats.
    private var lastAnimationForKey: [String: String] = [:]

    /// The current mapping key being played (for loop rotation).
    private var currentPlayingKey: String?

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
        print("[clippy] ClippyClaude \(ClippyVersion.display)")

        AuthToken.generate()

        animationEngine = AnimationEngine()
        animationEngine.onLoopRotation = { [weak self] in
            guard let self, let key = self.currentPlayingKey else { return }
            self.playMapping(key, loop: true)
        }

        let validAnims = Set(animationEngine.agentData.animations.keys)
        settings = SettingsManager.load(validAnimations: validAnims)

        window = ClippyWindow(animationEngine: animationEngine)
        window.onQuit = { [weak self] in self?.menuQuit() }
        window.onOpenSettings = { [weak self] in self?.openSettings() }
        window.onToggleDebugLog = { [weak self] in self?.toggleDebugLog() }
        // window.onToggleDosTerminal = { [weak self] in self?.toggleDosTerminal() }  // Temporarily deactivated
        window.onToggleKeyboardListener = { [weak self] in self?.toggleKeyboardListener() }
        window.orderFront(nil)

        setupStatusItem()
        setupKeyboardListener()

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
        let versionItem = NSMenuItem(title: "ClippyClaude \(ClippyVersion.display)", action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)
        menu.addItem(.separator())

        // Animations submenu (excluding hidden/unused animations)
        let animSubmenu = NSMenu()
        let animNames = animationEngine.agentData.animations.keys.sorted()
            .filter { !AnimationEngine.hiddenAnimations.contains($0) }
        for name in animNames {
            let item = NSMenuItem(title: name, action: #selector(menuAnim(_:)), keyEquivalent: "")
            item.target = self
            animSubmenu.addItem(item)
        }
        let animItem = NSMenuItem(title: "Animations", action: nil, keyEquivalent: "")
        animItem.submenu = animSubmenu
        menu.addItem(animItem)

        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings\u{2026}", action: #selector(menuOpenSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "Debug Log", action: #selector(menuToggleDebugLog(_:)), keyEquivalent: "d")
        // menu.addItem(withTitle: "DOS Terminal", action: #selector(menuToggleDosTerminal(_:)), keyEquivalent: "t")  // Temporarily deactivated
        let kbItem = NSMenuItem(title: "Keyboard Listener", action: #selector(menuToggleKeyboardListener(_:)), keyEquivalent: "k")
        kbItem.state = keyboardListener?.isRunning == true ? .on : .off
        menu.addItem(kbItem)
        menu.addItem(withTitle: "Reset Position", action: #selector(menuResetPosition), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(menuQuit), keyEquivalent: "q")

        for item in menu.items where item.action != nil {
            item.target = self
        }

        statusItem.menu = menu
    }

    @objc private func menuAnim(_ sender: NSMenuItem) {
        animationEngine.stopLooping()
        animationEngine.transition(to: sender.title, .blend)
    }

    @objc private func menuOpenSettings() {
        openSettings()
    }

    @objc private func menuResetPosition() {
        guard let screen = NSScreen.main else { return }
        let x = screen.visibleFrame.maxX - ClippyWindow.windowWidth - 40
        let y = screen.visibleFrame.minY + 40
        window.setFrameOrigin(NSPoint(x: x, y: y))
    }

    @objc private func menuToggleDebugLog(_ sender: NSMenuItem) {
        toggleDebugLog()
        sender.state = debugLogWindow?.isVisible == true ? .on : .off
    }

    // Temporarily deactivated
    // @objc private func menuToggleDosTerminal(_ sender: NSMenuItem) {
    //     toggleDosTerminal()
    //     sender.state = dosTerminal?.isVisible == true ? .on : .off
    // }

    @objc private func menuToggleKeyboardListener(_ sender: NSMenuItem) {
        toggleKeyboardListener()
        sender.state = keyboardListener?.isRunning == true ? .on : .off
    }

    // Temporarily deactivated
    // private func toggleDosTerminal() {
    //     if let win = dosTerminal, win.isVisible {
    //         win.close()
    //     } else {
    //         if dosTerminal == nil { dosTerminal = Win98TerminalWindow() }
    //         dosTerminal!.makeKeyAndOrderFront(nil)
    //     }
    // }

    private func toggleDebugLog() {
        if let win = debugLogWindow, win.isVisible {
            win.close()
        } else {
            if debugLogWindow == nil { debugLogWindow = DebugLogWindow() }
            debugLogWindow!.makeKeyAndOrderFront(nil)
        }
    }

    private func openSettings() {
        if let win = settingsWindow, win.isVisible {
            win.makeKeyAndOrderFront(nil)
            return
        }
        let allAnims = animationEngine.agentData.animations.keys.sorted()
            .filter { !AnimationEngine.hiddenAnimations.contains($0) }
        settingsWindow = SettingsWindow(settings: settings, allAnimations: allAnims)
        settingsWindow!.onSave = { [weak self] newSettings in
            guard let self else { return }
            self.settings = newSettings
            SettingsManager.save(newSettings)
            // Update keyboard listener
            self.keyboardListener?.debounceInterval = newSettings.ttyListenerDebounce
            if newSettings.ttyListenerEnabled {
                if !(self.keyboardListener?.isRunning ?? false) {
                    self.keyboardListener?.start()
                }
            } else {
                self.keyboardListener?.stop()
            }
        }
        settingsWindow!.makeKeyAndOrderFront(nil)
    }

    private func setupKeyboardListener() {
        keyboardListener = KeyboardListener()
        keyboardListener!.debounceInterval = settings.ttyListenerDebounce
        keyboardListener!.onTypingDetected = { [weak self] in
            guard let self else { return }
            guard self.animationEngine.isIdle || self.animationEngine.currentAnimation == nil else { return }
            self.playMapping("tty_typing")
        }
        if settings.ttyListenerEnabled {
            keyboardListener!.start()
        }
    }

    private func toggleKeyboardListener() {
        guard let listener = keyboardListener else { return }
        if listener.isRunning {
            listener.stop()
            settings.ttyListenerEnabled = false
        } else {
            listener.start()
            settings.ttyListenerEnabled = true
        }
        SettingsManager.save(settings)
    }

    @objc private func menuQuit() {
        animationEngine.transition(to: "GoodBye", .cut)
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
            playMapping("notification", substitutions: ["{message}": event.message ?? "Hey! Look at this!"])
        case "user_prompt":
            animationEngine.stopLooping()
            playMapping("user_prompt", loop: true)
        case "animation":
            animationEngine.stopLooping()
            animationEngine.transition(to: event.name ?? "Wave", .blend)
        default:
            animationEngine.transition(to: "Thinking", .blend)
        }
    }

    // MARK: - Pre-tool mapping

    private func toolKey(for toolName: String) -> String {
        let tool = toolName.lowercased()
        // More specific patterns first
        if tool.contains("websearch") { return "websearch" }
        if tool.contains("webfetch") || tool.contains("web_fetch") { return "webfetch" }
        if tool.contains("bash") { return "bash" }
        if tool.contains("read") { return "read" }
        if tool.contains("glob") { return "glob" }
        if tool.contains("grep") { return "grep" }
        if tool.contains("edit") { return "edit" }
        if tool.contains("write") { return "write" }
        if tool.contains("agent") { return "agent" }
        if tool.contains("task") || tool.contains("todo") { return "task" }
        if tool.contains("skill") { return "skill" }
        if tool.contains("notebook") { return "notebook" }
        if tool.contains("lsp") { return "lsp" }
        if tool.contains("mail") || tool.contains("gmail") || tool.contains("slack") || tool.contains("send") { return "mail" }
        if tool.contains("print") || tool.contains("pdf") { return "print" }
        if tool.contains("delete") || tool.contains("remove") || tool.contains("clean") { return "delete" }
        if tool.contains("cron") || tool.contains("schedule") { return "cron" }
        if tool.contains("ask") || tool.contains("question") { return "ask" }
        if tool.contains("gesture") || tool.contains("point") { return "gesture" }
        return "fallback"
    }

    private func handlePreTool(_ event: ClaudeEvent) {
        let key = toolKey(for: event.tool ?? "")
        playMapping(key, loop: true, substitutions: ["{tool}": event.tool ?? "a tool"])
    }

    // MARK: - Stop reason mapping

    private func handleStop(_ event: ClaudeEvent) {
        switch event.reason ?? "" {
        case "end_turn":
            playMapping("stop_end_turn")
        case "tool_use":
            playMapping("stop_tool_use", style: .queue)
        case "max_tokens":
            playMapping("stop_max_tokens", style: .cut)
        default:
            playMapping("stop_default")
        }
    }

    // MARK: - Generic mapping playback

    private func playMapping(_ key: String, style: TransitionStyle = .blend, loop: Bool = false,
                             substitutions: [String: String] = [:]) {
        let mapping = settings.toolMappings[key] ?? ToolMapping(animations: ["Thinking"], speech: "")
        let pool = mapping.animations.isEmpty ? ["Thinking"] : mapping.animations
        let anim = pickAnimation(pool, forKey: key)
        currentPlayingKey = loop ? key : nil
        animationEngine.transition(to: anim, style, loop: loop)

        var speech = mapping.speech
        for (placeholder, value) in substitutions {
            speech = speech.replacingOccurrences(of: placeholder, with: value)
        }
        if !speech.isEmpty { window.showSpeech(speech) }
    }
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
