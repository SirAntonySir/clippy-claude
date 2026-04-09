import AppKit

class DebugLogWindow: NSWindow {
    private let textView: NSTextView
    private let scrollView: NSScrollView
    private var logCount = 0

    init() {
        scrollView = NSScrollView()
        textView = NSTextView()

        let frame = NSRect(x: 100, y: 100, width: 480, height: 360)
        super.init(contentRect: frame, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                   backing: .buffered, defer: false)

        title = "Clippy Debug Log"
        isReleasedWhenClosed = false
        minSize = NSSize(width: 320, height: 200)

        scrollView.hasVerticalScroller = true
        scrollView.autoresizingMask = [.width, .height]
        scrollView.frame = NSRect(origin: .zero, size: frame.size)

        textView.isEditable = false
        textView.isSelectable = true
        textView.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        textView.backgroundColor = NSColor(white: 0.1, alpha: 1.0)
        textView.textColor = NSColor(white: 0.9, alpha: 1.0)
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true

        scrollView.documentView = textView
        contentView = scrollView
    }

    func log(_ event: ClaudeEvent) {
        logCount += 1
        let ts = Self.timestamp()
        var parts = ["#\(logCount)", ts, event.type]
        if let tool = event.tool, !tool.isEmpty { parts.append("tool=\(tool)") }
        if let reason = event.reason, !reason.isEmpty { parts.append("reason=\(reason)") }
        if let msg = event.message, !msg.isEmpty { parts.append("msg=\"\(msg)\"") }
        if let name = event.name, !name.isEmpty { parts.append("name=\(name)") }
        if let tty = event.tty, !tty.isEmpty { parts.append("tty=\(tty)") }

        let line = parts.joined(separator: "  ") + "\n"
        let colored = NSAttributedString(string: line, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: Self.colorForType(event.type),
        ])

        textView.textStorage?.append(colored)
        textView.scrollToEndOfDocument(nil)
    }

    private static let timestampFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss.SSS"
        return df
    }()

    private static func timestamp() -> String {
        timestampFormatter.string(from: Date())
    }

    private static func colorForType(_ type: String) -> NSColor {
        switch type {
        case "pre_tool":     return NSColor(red: 0.5, green: 0.8, blue: 1.0, alpha: 1.0)
        case "post_tool":    return NSColor(red: 0.6, green: 0.9, blue: 0.6, alpha: 1.0)
        case "stop":         return NSColor(red: 1.0, green: 0.7, blue: 0.4, alpha: 1.0)
        case "notification": return NSColor(red: 1.0, green: 0.4, blue: 0.4, alpha: 1.0)
        case "user_prompt":  return NSColor(red: 0.9, green: 0.8, blue: 0.5, alpha: 1.0)
        default:             return NSColor(white: 0.75, alpha: 1.0)
        }
    }
}
