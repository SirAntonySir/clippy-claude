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

        animationEngine.playAnimation("Show")
        animationEngine.scheduleIdleSpeech()
    }

    // MARK: - View setup

    private func setupViews() {
        let container = NSView(frame: contentView!.bounds)
        container.wantsLayer = true
        contentView = container

        // Sprite view — scaled 1.5x, anchored at bottom center
        let scale: CGFloat = 1.5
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

    // MARK: - Click handling

    override func mouseDown(with event: NSEvent) {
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
}
