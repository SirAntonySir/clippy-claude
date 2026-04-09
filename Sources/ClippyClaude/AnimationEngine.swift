import AppKit

// MARK: - Agent data model

struct AgentData: Codable {
    let framesize: [Int]
    let animations: [String: Animation]

    struct Animation: Codable {
        let frames: [Frame]
    }

    struct Frame: Codable {
        let duration: Int
        let images: [[Int]]?
        let sound: String?
        let exitBranch: Int?
        let branching: Branching?
    }

    struct Branching: Codable {
        let branches: [Branch]
    }

    struct Branch: Codable {
        let frameIndex: Int
        let weight: Int
    }
}

// MARK: - Transition styles

enum TransitionStyle {
    /// Hard cut — no blending. For urgent state changes (errors, notifications).
    case cut
    /// Cross-fade via CATransition. For normal animation switches.
    case blend
    /// Wait for current animation to finish, then blend into the next.
    /// Falls back to blend if already idle.
    case queue
}

// MARK: - Animation engine

class AnimationEngine {
    let agentData: AgentData
    let frameWidth: Int
    let frameHeight: Int

    private(set) var currentAnimation: String?
    var onFrameUpdate: ((NSImage) -> Void)?
    var onSpeech: ((String) -> Void)?

    /// Called right before a blended transition starts — the window adds a CATransition.
    var onTransition: (() -> Void)?

    private let cgSpriteSheet: CGImage
    private var frameIndex = 0
    private var animationTimer: Timer?
    private var idleTimer: Timer?
    private var idleSpeechTimer: Timer?
    private var pendingTransition: (name: String, loop: Bool)?
    private var isExiting = false
    private var idleCycleCount = 0
    private var generation = 0

    /// When true, the current animation loops until explicitly stopped (e.g. by post_tool).
    private(set) var looping = false
    private var loopStartTime: Date?
    private var loopRotationTimer: Timer?

    /// Called when a looping animation has been playing for too long and should rotate.
    /// AppDelegate wires this to pick a new animation from the current pool.
    var onLoopRotation: (() -> Void)?

    /// How long a looping animation plays before requesting a rotation (seconds).
    var loopRotationInterval: TimeInterval = 20.0

    /// Animations that play once and never loop (narrative/one-shot animations).
    private let oneShotAnimations: Set<String> = [
        "SendMail", "Greeting", "GoodBye", "Congratulate", "Wave",
        "GetAttention", "EmptyTrash", "GetWizardy", "Alert",
        "Hide", "Show","LookDown", "LookDownLeft", "LookDownRight",
        "LookLeft", "LookRight",
        "LookUp", "LookUpLeft", "LookUpRight"
    ]

    /// Animations excluded from menus (mislabeled, duplicates, or not useful).
    static let hiddenAnimations: Set<String> = [
        "Hide", "Show", "IdleAtom", "IdleSideToSide", "RestPose",
        "Alert",    // Mislabeled — actually headphones, duplicate of Hearing_1
        "GetWizardy", // Same hold frame as Congratulate
    ]

    private let idleMessages = [
        "It looks like you\u{2019}re coding. Need help?",
        "I\u{2019}m waiting for Claude!",
        "Type something in Claude Code!",
        "I\u{2019}m here if you need me!",
        "Double-click me to jump to your terminal!",
        "Did you know I have 43 animations?",
        "I\u{2019}ve been here since \u{2019}97!",
    ]

    private let idleAnimations = [
        "Idle1_1", "IdleEyeBrowRaise", "IdleFingerTap", "IdleHeadScratch",
        "LookDown", "LookDownLeft", "LookDownRight",
        "LookLeft", "LookRight",
        "LookUp", "LookUpLeft", "LookUpRight",
        "Explain",
    ]

    private let snoozeAnimations = ["IdleSnooze", "IdleRopePile"]

    var isIdle: Bool {
        guard let anim = currentAnimation else { return true }
        return anim.hasPrefix("Idle") || anim == "RestPose"
    }

    init() {
        guard let dataURL = Bundle.module.url(forResource: "agent", withExtension: "json") else {
            fatalError("[clippy] Missing agent.json in bundle")
        }
        guard let imageURL = Bundle.module.url(forResource: "map", withExtension: "png") else {
            fatalError("[clippy] Missing map.png in bundle")
        }

        do {
            let data = try Data(contentsOf: dataURL)
            self.agentData = try JSONDecoder().decode(AgentData.self, from: data)
        } catch {
            fatalError("[clippy] Failed to load agent.json: \(error)")
        }

        guard let provider = CGDataProvider(url: imageURL as CFURL),
              let image = CGImage(pngDataProviderSource: provider, decode: nil,
                                  shouldInterpolate: false, intent: .defaultIntent) else {
            fatalError("[clippy] Failed to load sprite sheet from map.png")
        }
        self.cgSpriteSheet = image

        self.frameWidth = agentData.framesize[0]
        self.frameHeight = agentData.framesize[1]
    }

    deinit {
        animationTimer?.invalidate()
        idleTimer?.invalidate()
        idleSpeechTimer?.invalidate()
        loopRotationTimer?.invalidate()
    }

    // MARK: - Transition API

    /// Primary API for switching animations with a transition style.
    ///
    /// Rules:
    /// - One-shot animations play to completion and cannot be interrupted (except by `.cut`).
    /// - A looping animation is not restarted if the same animation is requested again.
    /// - When leaving a loop, the engine follows `exitBranch` frames for a graceful outro
    ///   before transitioning to the next animation.
    func transition(to name: String, _ style: TransitionStyle = .blend, loop: Bool = false) {
        let animName = agentData.animations[name] != nil ? name : "Idle1_1"
        let effectiveLoop = loop && !oneShotAnimations.contains(animName)

        switch style {
        case .cut:
            // Urgent — always interrupt everything, play immediately
            pendingTransition = nil
            isExiting = false
            looping = effectiveLoop
            cancelLoopRotationTimer()
            if effectiveLoop { startLoopRotationTimer() }
            playAnimation(animName)

        case .blend:
            // Same animation already looping → keep going, don't restart
            if animName == currentAnimation && looping {
                return
            }

            // One-shot playing → queue after it finishes
            if let current = currentAnimation, oneShotAnimations.contains(current), !isExiting {
                pendingTransition = (animName, effectiveLoop)
                return
            }

            // Currently looping → exit gracefully via exitBranch, then play new animation
            if looping {
                pendingTransition = (animName, effectiveLoop)
                looping = false
                isExiting = true
                cancelLoopRotationTimer()
                return
            }

            // Already exiting → just update the pending target
            if isExiting {
                pendingTransition = (animName, effectiveLoop)
                return
            }

            // Normal blend — play immediately
            pendingTransition = nil
            looping = effectiveLoop
            cancelLoopRotationTimer()
            if effectiveLoop { startLoopRotationTimer() }
            if currentAnimation != nil { onTransition?() }
            playAnimation(animName)

        case .queue:
            if animName == currentAnimation { return }
            if currentAnimation != nil && !isIdle {
                pendingTransition = (animName, effectiveLoop)
            } else {
                pendingTransition = nil
                looping = effectiveLoop
                cancelLoopRotationTimer()
                if effectiveLoop { startLoopRotationTimer() }
                if currentAnimation != nil { onTransition?() }
                playAnimation(animName)
            }
        }
    }

    /// Stop looping and begin the exit sequence (follows exitBranch frames).
    func stopLooping() {
        guard looping else { return }
        looping = false
        isExiting = true
        cancelLoopRotationTimer()
    }

    // MARK: - Loop rotation

    private func startLoopRotationTimer() {
        loopStartTime = Date()
        loopRotationTimer?.invalidate()
        loopRotationTimer = Timer.scheduledTimer(withTimeInterval: loopRotationInterval, repeats: false) { [weak self] _ in
            guard let self, self.looping else { return }
            self.onLoopRotation?()
        }
    }

    private func cancelLoopRotationTimer() {
        loopRotationTimer?.invalidate()
        loopRotationTimer = nil
        loopStartTime = nil
    }

    // MARK: - Playback (internal)

    func playAnimation(_ name: String) {
        var animName = name
        if agentData.animations[animName] == nil {
            print("[clippy] Unknown animation: \(animName), falling back to Idle1_1")
            animName = "Idle1_1"
        }

        animationTimer?.invalidate()
        animationTimer = nil
        idleTimer?.invalidate()
        idleTimer = nil

        generation += 1
        let gen = generation

        currentAnimation = animName
        frameIndex = 0

        guard let anim = agentData.animations[animName] else { return }
        renderNextFrame(anim, generation: gen)
    }

    private func renderNextFrame(_ anim: AgentData.Animation, generation gen: Int) {
        guard gen == generation else { return }
        guard frameIndex < anim.frames.count else {
            onAnimationEnd()
            return
        }

        let frame = anim.frames[frameIndex]

        // Extract and display frame
        if let images = frame.images, let coords = images.first, coords.count >= 2,
           let image = extractFrame(x: coords[0], y: coords[1]) {
            onFrameUpdate?(image)
        }

        // Exit sequence: follow exitBranch or advance sequentially (skip branching to avoid re-looping)
        if isExiting {
            if let exitIdx = frame.exitBranch {
                frameIndex = exitIdx
            } else {
                frameIndex += 1
            }
            scheduleNextFrame(anim, delay: frame.duration, generation: gen)
            return
        }

        // Handle probabilistic branching (cumulative weights)
        if let branching = frame.branching {
            let roll = Double.random(in: 0...100)
            var cumulative: Double = 0
            for branch in branching.branches {
                cumulative += Double(branch.weight)
                if roll <= cumulative {
                    frameIndex = branch.frameIndex
                    scheduleNextFrame(anim, delay: frame.duration, generation: gen)
                    return
                }
            }
        }

        frameIndex += 1
        scheduleNextFrame(anim, delay: frame.duration, generation: gen)
    }

    private func scheduleNextFrame(_ anim: AgentData.Animation, delay: Int, generation gen: Int) {
        let seconds = max(0.01, Double(delay) / 1000.0)
        animationTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            self?.renderNextFrame(anim, generation: gen)
        }
    }

    private func onAnimationEnd() {
        // If looping, replay the same animation
        if looping, let animName = currentAnimation, let animation = agentData.animations[animName] {
            frameIndex = 0
            renderNextFrame(animation, generation: generation)
            return
        }

        isExiting = false
        currentAnimation = nil

        // Play pending transition if one was queued (from loop exit, one-shot completion, or .queue)
        if let pending = pendingTransition {
            pendingTransition = nil
            looping = pending.loop
            cancelLoopRotationTimer()
            if pending.loop { startLoopRotationTimer() }
            onTransition?()
            playAnimation(pending.name)
            return
        }

        idleCycleCount += 1

        let delay = 2.0 + Double.random(in: 0...4)
        idleTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self, self.currentAnimation == nil else { return }

            // After many idle cycles, Clippy falls asleep
            if self.idleCycleCount > 5 && Bool.random(),
               let snooze = self.snoozeAnimations.randomElement() {
                self.onTransition?()
                self.playAnimation(snooze)
            } else if let pick = self.idleAnimations.randomElement() {
                self.onTransition?()
                self.playAnimation(pick)
            }
        }
    }

    // MARK: - Sprite extraction

    private func extractFrame(x: Int, y: Int) -> NSImage? {
        let rect = CGRect(x: x, y: y, width: frameWidth, height: frameHeight)
        guard let cropped = cgSpriteSheet.cropping(to: rect) else { return nil }
        return NSImage(cgImage: cropped, size: NSSize(width: frameWidth, height: frameHeight))
    }

    // MARK: - Idle speech

    func scheduleIdleSpeech() {
        idleSpeechTimer?.invalidate()
        let delay = 30.0 + Double.random(in: 0...30)
        idleSpeechTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            if self.isIdle || self.currentAnimation == nil,
               let msg = self.idleMessages.randomElement() {
                self.onSpeech?(msg)
            }
            self.scheduleIdleSpeech()
        }
    }

    func resetIdleSpeechTimer() {
        idleCycleCount = 0
        scheduleIdleSpeech()
    }
}
