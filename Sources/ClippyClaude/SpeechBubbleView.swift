import AppKit

class SpeechBubbleView: NSView {
    private let label: NSTextField
    private var hideTimer: Timer?
    private let pointerHeight: CGFloat = 12
    private let pointerWidth: CGFloat = 16
    private let cornerRadius: CGFloat = 4
    // Classic Windows InfoTip yellow (#FFFFE1)
    private let bubbleColor = NSColor(red: 1, green: 1, blue: 0.882, alpha: 1)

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
        layer?.shadowColor = NSColor.black.withAlphaComponent(0.25).cgColor
        layer?.shadowOffset = CGSize(width: 2, height: -2)
        layer?.shadowRadius = 3
        layer?.shadowOpacity = 1

        label.font = NSFont.systemFont(ofSize: 11)
        label.textColor = .black
        label.backgroundColor = .clear
        label.isBordered = false
        label.isEditable = false
        label.isSelectable = false
        label.alignment = .left
        addSubview(label)

        isHidden = true
    }

    func show(text: String, duration: TimeInterval = 4.0) {
        label.stringValue = text

        let maxWidth: CGFloat = 180
        let labelSize = label.sizeThatFits(NSSize(width: maxWidth - 20, height: .greatestFiniteMagnitude))
        let bubbleWidth = min(maxWidth, labelSize.width + 20)
        let bubbleHeight = labelSize.height + 14 + pointerHeight

        if let parent = superview {
            // Offset slightly right so the left pointer aligns toward Clippy
            let x = (parent.bounds.width - bubbleWidth) / 2 + 10
            frame = NSRect(x: x, y: frame.origin.y, width: bubbleWidth, height: bubbleHeight)
        }

        label.frame = NSRect(x: 10, y: pointerHeight + 7, width: bounds.width - 20, height: labelSize.height)

        isHidden = false
        needsDisplay = true

        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            self?.isHidden = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !isHidden else { return }

        let rect = NSRect(
            x: 0.5, y: pointerHeight + 0.5,
            width: bounds.width - 1, height: bounds.height - pointerHeight - 1
        )
        let r = cornerRadius

        // Single unified path: rounded rect with callout pointer at bottom-left
        let path = NSBezierPath()

        // Start at top-left (after corner)
        path.move(to: NSPoint(x: rect.minX + r, y: rect.maxY))
        // Top edge → top-right corner
        path.line(to: NSPoint(x: rect.maxX - r, y: rect.maxY))
        path.appendArc(withCenter: NSPoint(x: rect.maxX - r, y: rect.maxY - r),
                       radius: r, startAngle: 90, endAngle: 0, clockwise: true)
        // Right edge → bottom-right corner
        path.line(to: NSPoint(x: rect.maxX, y: rect.minY + r))
        path.appendArc(withCenter: NSPoint(x: rect.maxX - r, y: rect.minY + r),
                       radius: r, startAngle: 0, endAngle: 270, clockwise: true)
        // Bottom edge → pointer
        let pxRight: CGFloat = 30
        let pxLeft: CGFloat = 14
        path.line(to: NSPoint(x: pxRight, y: rect.minY))
        path.line(to: NSPoint(x: pxLeft, y: rect.minY - pointerHeight))
        path.line(to: NSPoint(x: pxLeft, y: rect.minY))
        // Bottom edge remainder → bottom-left corner
        path.line(to: NSPoint(x: rect.minX + r, y: rect.minY))
        path.appendArc(withCenter: NSPoint(x: rect.minX + r, y: rect.minY + r),
                       radius: r, startAngle: 270, endAngle: 180, clockwise: true)
        // Left edge → top-left corner
        path.line(to: NSPoint(x: rect.minX, y: rect.maxY - r))
        path.appendArc(withCenter: NSPoint(x: rect.minX + r, y: rect.maxY - r),
                       radius: r, startAngle: 180, endAngle: 90, clockwise: true)
        path.close()

        bubbleColor.setFill()
        path.fill()
        NSColor(white: 0.2, alpha: 1).setStroke()
        path.lineWidth = 1
        path.stroke()
    }
}
