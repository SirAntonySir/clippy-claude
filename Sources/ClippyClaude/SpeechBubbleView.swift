import AppKit

class SpeechBubbleView: NSView {
    private let label: NSTextField
    private var hideTimer: Timer?
    private let triangleHeight: CGFloat = 10
    private let bubbleColor = NSColor(red: 1, green: 1, blue: 0.8, alpha: 1)

    override init(frame: NSRect) {
        label = NSTextField(wrappingLabelWithString: "")
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        label = NSTextField(wrappingLabelWithString: "")
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        wantsLayer = true

        label.font = NSFont.systemFont(ofSize: 11)
        label.textColor = .black
        label.backgroundColor = .clear
        label.isBordered = false
        label.isEditable = false
        label.isSelectable = false
        label.alignment = .center
        addSubview(label)

        isHidden = true
    }

    func show(text: String, duration: TimeInterval = 4.0) {
        label.stringValue = text

        // Size to fit content
        let maxWidth: CGFloat = 180
        let labelSize = label.sizeThatFits(NSSize(width: maxWidth - 24, height: .greatestFiniteMagnitude))
        let bubbleWidth = min(maxWidth, labelSize.width + 24)
        let bubbleHeight = labelSize.height + 16 + triangleHeight

        // Center horizontally in parent
        if let parent = superview {
            let x = (parent.bounds.width - bubbleWidth) / 2
            frame = NSRect(x: x, y: frame.origin.y, width: bubbleWidth, height: bubbleHeight)
        }

        label.frame = NSRect(x: 12, y: triangleHeight + 8, width: bounds.width - 24, height: labelSize.height)

        isHidden = false
        needsDisplay = true

        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            self?.isHidden = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !isHidden else { return }

        let bubbleRect = NSRect(
            x: 1, y: triangleHeight + 1,
            width: bounds.width - 2, height: bounds.height - triangleHeight - 2
        )

        // Bubble body
        let path = NSBezierPath(roundedRect: bubbleRect, xRadius: 8, yRadius: 8)
        bubbleColor.setFill()
        path.fill()
        NSColor.black.setStroke()
        path.lineWidth = 2
        path.stroke()

        // Triangle pointer
        let midX = bounds.midX
        let tri = NSBezierPath()
        tri.move(to: NSPoint(x: midX - 10, y: triangleHeight + 1))
        tri.line(to: NSPoint(x: midX, y: 0))
        tri.line(to: NSPoint(x: midX + 10, y: triangleHeight + 1))
        tri.close()
        bubbleColor.setFill()
        tri.fill()
        NSColor.black.setStroke()
        tri.lineWidth = 2
        tri.stroke()

        // Cover the seam where triangle meets bubble
        let cover = NSBezierPath()
        cover.move(to: NSPoint(x: midX - 11, y: triangleHeight + 2))
        cover.line(to: NSPoint(x: midX + 11, y: triangleHeight + 2))
        bubbleColor.setStroke()
        cover.lineWidth = 3
        cover.stroke()
    }
}
