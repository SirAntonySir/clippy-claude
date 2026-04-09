import AppKit
import QuartzCore

class ClippyWindow: NSWindow {
    static let windowWidth: CGFloat = 200
    static let windowHeight: CGFloat = 250

    let animationEngine: AnimationEngine
    private let spriteView: NSImageView
    private let speechBubble: SpeechBubbleView
    private var clickTimer: Timer?
    private var isDragging = false

    /// Callbacks wired by AppDelegate for context menu actions.
    var onQuit: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onToggleDebugLog: (() -> Void)?
    // var onToggleDosTerminal: (() -> Void)?  // Temporarily deactivated
    var onToggleKeyboardListener: (() -> Void)?

    init(animationEngine: AnimationEngine) {
        self.animationEngine = animationEngine
        self.spriteView = NSImageView()
        self.speechBubble = SpeechBubbleView()

        // Position at bottom-right of screen
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let x = screen.visibleFrame.maxX - Self.windowWidth - 40
        let y = screen.visibleFrame.minY + 40
        let frame = NSRect(x: x, y: y, width: Self.windowWidth, height: Self.windowHeight)

        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)

        isOpaque = false
        backgroundColor = .clear
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hasShadow = false

        setupViews()

        // Normal frame updates — just swap the image
        animationEngine.onFrameUpdate = { [weak self] image in
            self?.spriteView.image = image
        }

        // Transition signal — add a CATransition for a cross-fade
        animationEngine.onTransition = { [weak self] in
            guard let layer = self?.spriteView.layer else { return }
            let transition = CATransition()
            transition.type = .fade
            transition.duration = 0.15
            transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(transition, forKey: "animationTransition")
        }

        animationEngine.onSpeech = { [weak self] text in
            self?.showSpeech(text)
        }

        animationEngine.playAnimation("Greeting")
        animationEngine.scheduleIdleSpeech()
    }

    // MARK: - View setup

    private func setupViews() {
        let container = NSView(frame: contentView!.bounds)
        container.wantsLayer = true
        contentView = container

        // Sprite view — scale to fit window width with some padding
        let scale: CGFloat = (container.bounds.width - 14) / CGFloat(animationEngine.frameWidth)
        let fw = CGFloat(animationEngine.frameWidth) * scale
        let fh = CGFloat(animationEngine.frameHeight) * scale
        let spriteX = (container.bounds.width - fw) / 2

        spriteView.frame = NSRect(x: spriteX, y: 0, width: fw, height: fh)
        spriteView.imageScaling = .scaleProportionallyUpOrDown
        spriteView.wantsLayer = true
        spriteView.layer?.magnificationFilter = .nearest  // pixel-art crispness
        spriteView.autoresizingMask = [.minXMargin, .maxXMargin]
        container.addSubview(spriteView)

        // Speech bubble above the sprite
        speechBubble.frame = NSRect(x: 0, y: fh + 8, width: container.bounds.width, height: 90)
        speechBubble.autoresizingMask = [.width]
        container.addSubview(speechBubble)
    }

    // MARK: - Speech

    func showSpeech(_ text: String, duration: TimeInterval = 4.0) {
        speechBubble.show(text: text, duration: duration)
    }

    // MARK: - Event dispatch

    override func sendEvent(_ event: NSEvent) {
        // Borderless windows don't reliably propagate right-click from views
        // back to the window, so intercept it here.
        if event.type == .rightMouseDown {
            rightMouseDown(with: event)
            return
        }
        super.sendEvent(event)
    }

    // MARK: - Click handling

    override func mouseDown(with event: NSEvent) {
        print("[clippy] mouseDown at \(event.locationInWindow), clickCount=\(event.clickCount)")
        isDragging = false

        if event.clickCount == 2 {
            clickTimer?.invalidate()
            clickTimer = nil
            TerminalFocus.focus()
            return
        }

        clickTimer?.invalidate()
        clickTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in
            guard let self, !self.isDragging else { return }
            self.animationEngine.transition(to: "Wave", .blend)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        isDragging = true
        clickTimer?.invalidate()
        clickTimer = nil

        setFrameOrigin(NSPoint(
            x: frame.origin.x + event.deltaX,
            y: frame.origin.y - event.deltaY
        ))
    }

    // MARK: - Right-click context menu

    override func rightMouseDown(with event: NSEvent) {
        print("[clippy] rightMouseDown at \(event.locationInWindow), clickCount=\(event.clickCount)")
        let menu = NSMenu()

        // Animations submenu (excluding hidden/unused animations)
        let animSubmenu = NSMenu()
        let animNames = animationEngine.agentData.animations.keys.sorted()
            .filter { !AnimationEngine.hiddenAnimations.contains($0) }
        for name in animNames {
            let item = NSMenuItem(title: name, action: #selector(contextPlayAnimation(_:)), keyEquivalent: "")
            item.target = self
            animSubmenu.addItem(item)
        }
        let animItem = NSMenuItem(title: "Animations", action: nil, keyEquivalent: "")
        animItem.submenu = animSubmenu
        menu.addItem(animItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings\u{2026}", action: #selector(contextOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let debugItem = NSMenuItem(title: "Debug Log", action: #selector(contextToggleDebugLog), keyEquivalent: "d")
        debugItem.target = self
        menu.addItem(debugItem)

        // DOS Terminal temporarily deactivated
        // let dosItem = NSMenuItem(title: "DOS Terminal", action: #selector(contextToggleDosTerminal), keyEquivalent: "t")
        // dosItem.target = self
        // menu.addItem(dosItem)

        let kbItem = NSMenuItem(title: "Keyboard Listener", action: #selector(contextToggleKeyboardListener), keyEquivalent: "k")
        kbItem.target = self
        menu.addItem(kbItem)

        let resetItem = NSMenuItem(title: "Reset Position", action: #selector(contextResetPosition), keyEquivalent: "")
        resetItem.target = self
        menu.addItem(resetItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Clippy", action: #selector(contextQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.addItem(.separator())
        let versionItem = NSMenuItem(title: "ClippyClaude \(ClippyVersion.display)", action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)

        // Show context menu at click location
        let locationInWindow = event.locationInWindow
        menu.popUp(positioning: nil, at: locationInWindow, in: contentView)
    }

    @objc private func contextPlayAnimation(_ sender: NSMenuItem) {
        animationEngine.stopLooping()
        animationEngine.transition(to: sender.title, .blend)
    }

    @objc private func contextOpenSettings() {
        onOpenSettings?()
    }

    @objc private func contextToggleDebugLog() {
        onToggleDebugLog?()
    }

    // Temporarily deactivated
    // @objc private func contextToggleDosTerminal() {
    //     onToggleDosTerminal?()
    // }

    @objc private func contextToggleKeyboardListener() {
        onToggleKeyboardListener?()
    }

    @objc private func contextResetPosition() {
        guard let screen = NSScreen.main else { return }
        let x = screen.visibleFrame.maxX - Self.windowWidth - 40
        let y = screen.visibleFrame.minY + 40
        setFrameOrigin(NSPoint(x: x, y: y))
    }

    @objc private func contextQuit() {
        onQuit?()
    }
}
