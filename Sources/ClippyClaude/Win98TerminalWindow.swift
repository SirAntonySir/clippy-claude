import AppKit
import Darwin

// MARK: - Win98 Color Palette & Drawing Helpers

enum W98 {
    static let face       = c(0xC0, 0xC0, 0xC0)
    static let highlight  = NSColor.white
    static let light      = c(0xDF, 0xDF, 0xDF)
    static let shadow     = c(0x80, 0x80, 0x80)
    static let darkShadow = NSColor.black
    static let titleStart = c(0x00, 0x00, 0x80)
    static let titleEnd   = c(0x10, 0x84, 0xD0)
    static let termBg     = NSColor.black
    static let termText   = c(0xC0, 0xC0, 0xC0)
    static let promptText = NSColor.white

    // Layout
    static let border: CGFloat   = 4
    static let titleH: CGFloat   = 20
    static let toolbarH: CGFloat = 26

    private static func c(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }

    // MARK: 3D bevel drawing (macOS coords: Y=0 at bottom)

    static func drawRaised(_ r: NSRect) {
        highlight.setFill()
        NSRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1).fill()
        NSRect(x: r.minX, y: r.minY, width: 1, height: r.height).fill()
        darkShadow.setFill()
        NSRect(x: r.minX, y: r.minY, width: r.width, height: 1).fill()
        NSRect(x: r.maxX - 1, y: r.minY, width: 1, height: r.height).fill()
        light.setFill()
        NSRect(x: r.minX + 1, y: r.maxY - 2, width: r.width - 2, height: 1).fill()
        NSRect(x: r.minX + 1, y: r.minY + 1, width: 1, height: r.height - 2).fill()
        shadow.setFill()
        NSRect(x: r.minX + 1, y: r.minY + 1, width: r.width - 2, height: 1).fill()
        NSRect(x: r.maxX - 2, y: r.minY + 1, width: 1, height: r.height - 2).fill()
    }

    static func drawSunken(_ r: NSRect) {
        shadow.setFill()
        NSRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1).fill()
        NSRect(x: r.minX, y: r.minY, width: 1, height: r.height).fill()
        highlight.setFill()
        NSRect(x: r.minX, y: r.minY, width: r.width, height: 1).fill()
        NSRect(x: r.maxX - 1, y: r.minY, width: 1, height: r.height).fill()
        darkShadow.setFill()
        NSRect(x: r.minX + 1, y: r.maxY - 2, width: r.width - 2, height: 1).fill()
        NSRect(x: r.minX + 1, y: r.minY + 1, width: 1, height: r.height - 2).fill()
        light.setFill()
        NSRect(x: r.minX + 1, y: r.minY + 1, width: r.width - 2, height: 1).fill()
        NSRect(x: r.maxX - 2, y: r.minY + 1, width: 1, height: r.height - 2).fill()
    }

    static func drawButton(_ r: NSRect, pressed: Bool = false) {
        face.setFill()
        r.fill()
        if pressed { drawSunken(r) } else { drawRaised(r) }
    }
}

// MARK: - Terminal Text View (captures all keyboard input, forwards to PTY)

private class TerminalTextView: NSTextView {
    var sendInput: ((String) -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        // Cmd+V → paste
        if flags.contains(.command), event.charactersIgnoringModifiers == "v" {
            paste(nil)
            return
        }
        // Cmd+C → copy selection or send Ctrl+C
        if flags.contains(.command), event.charactersIgnoringModifiers == "c" {
            if selectedRange().length > 0 { copy(nil) } else { sendInput?("\u{03}") }
            return
        }

        // Ctrl+key → control character
        if flags.contains(.control),
           let chars = event.charactersIgnoringModifiers,
           let scalar = chars.unicodeScalars.first,
           scalar.value < 128 {
            if let controlChar = UnicodeScalar(scalar.value & 0x1F) {
                sendInput?(String(controlChar))
            }
            return
        }

        // Handle keys by keyCode (bypasses input method for reliable terminal I/O)
        switch event.keyCode {
        case 36:  sendInput?("\r")           // Return
        case 48:  sendInput?("\t")           // Tab
        case 51:  sendInput?("\u{7F}")       // Backspace
        case 117: sendInput?("\u{1B}[3~")    // Forward delete
        case 126: sendInput?("\u{1B}[A")     // Up
        case 125: sendInput?("\u{1B}[B")     // Down
        case 124: sendInput?("\u{1B}[C")     // Right
        case 123: sendInput?("\u{1B}[D")     // Left
        case 115: sendInput?("\u{1B}[H")     // Home
        case 119: sendInput?("\u{1B}[F")     // End
        default:
            if let chars = event.characters, !chars.isEmpty {
                sendInput?(chars)
            }
        }
    }

    override func paste(_ sender: Any?) {
        if let text = NSPasteboard.general.string(forType: .string) { sendInput?(text) }
    }

    // Block all direct text editing — shell echo handles display
    override func insertText(_ string: Any, replacementRange: NSRange) {}
    override func insertNewline(_ sender: Any?) {}
    override func deleteBackward(_ sender: Any?) {}
}

// MARK: - Win98 Terminal Window

class Win98TerminalWindow: NSWindow {
    private let chrome: Win98Chrome

    override var canBecomeKey: Bool { true }

    init() {
        chrome = Win98Chrome()

        let screen = NSScreen.main ?? NSScreen.screens.first
        let x = (screen?.visibleFrame.minX ?? 0) + 60
        let y = (screen?.visibleFrame.midY ?? 200) - 175
        let frame = NSRect(x: x, y: y, width: 560, height: 380)

        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)

        isOpaque = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        hasShadow = true
        level = .floating

        chrome.frame = NSRect(origin: .zero, size: frame.size)
        chrome.parentWindow = self
        contentView = chrome
        chrome.setupTerminal()
        chrome.startShell()
    }

    override func makeKeyAndOrderFront(_ sender: Any?) {
        super.makeKeyAndOrderFront(sender)
        chrome.restartShellIfNeeded()
        chrome.focusTerminal()
    }

    // Borderless windows don't auto-activate on click
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            makeKey()
        }
        super.sendEvent(event)
    }

    override func close() {
        chrome.stopShell()
        super.close()
    }

}

// MARK: - Chrome View (draws Win98 decorations + hosts PTY-backed terminal)

private class Win98Chrome: NSView {
    weak var parentWindow: Win98TerminalWindow?

    private let scrollView = NSScrollView()
    private let textView = TerminalTextView()
    private let termFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)

    // PTY state
    private var masterFd: Int32 = -1
    private var shellPid: pid_t = 0
    private var readSource: DispatchSourceRead?

    // Output processing state
    private var lineBuffer = ""
    private var currentLineStart: Int = 0
    private var pendingCR = false

    // Mouse state
    private var isDragging = false
    private var isResizing = false
    private var dragStart = NSPoint.zero
    private var frameAtDrag = NSRect.zero

    // Button rects (recomputed in draw)
    private var closeBtnRect = NSRect.zero
    private var maxBtnRect = NSRect.zero
    private var minBtnRect = NSRect.zero
    private var isMaximized = false
    private var restoreFrame = NSRect.zero

    // MARK: - Setup

    func setupTerminal() {
        wantsLayer = true

        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = true
        textView.backgroundColor = W98.termBg
        textView.font = termFont
        textView.textColor = W98.termText
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 4, height: 2)
        textView.insertionPointColor = W98.termText
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextCompletionEnabled = false

        textView.sendInput = { [weak self] text in
            self?.sendToShell(text)
        }

        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = false
        scrollView.drawsBackground = false
        scrollView.documentView = textView
        scrollView.scrollerStyle = .legacy

        addSubview(scrollView)
        layoutTerminal()
    }

    func focusTerminal() {
        parentWindow?.makeFirstResponder(textView)
    }

    private func layoutTerminal() {
        let inset = W98.border + 2
        let topChrome = W98.border + W98.titleH + W98.toolbarH + 2
        scrollView.frame = NSRect(
            x: inset, y: inset,
            width: bounds.width - 2 * inset,
            height: bounds.height - topChrome - inset
        )
    }

    override func layout() {
        super.layout()
        layoutTerminal()
        updateTerminalSize()
    }

    // MARK: - Shell lifecycle

    func startShell() {
        var ws = terminalSize()
        var master: Int32 = 0
        let pid = forkpty(&master, nil, nil, &ws)

        if pid == 0 {
            // Child — exec the shell
            setenv("TERM", "dumb", 1)
            setenv("LANG", "en_US.UTF-8", 1)
            let argv: [UnsafeMutablePointer<CChar>?] = [strdup("zsh"), strdup("--login"), nil]
            argv.withUnsafeBufferPointer { buf in
                guard let base = buf.baseAddress else { _exit(1) }
                _ = execv("/bin/zsh", base)
            }
            _exit(1)
        }

        guard pid > 0 else {
            appendText("[Failed to start shell]\n", color: W98.termText)
            return
        }

        masterFd = master
        shellPid = pid

        let source = DispatchSource.makeReadSource(fileDescriptor: master, queue: .global())
        source.setEventHandler { [weak self] in
            var buf = [UInt8](repeating: 0, count: 8192)
            let n = read(master, &buf, buf.count)
            if n > 0 {
                let data = Data(buf[0..<n])
                DispatchQueue.main.async { self?.processOutput(data) }
            } else {
                DispatchQueue.main.async { self?.shellDidExit() }
            }
        }
        source.resume()
        readSource = source
    }

    func stopShell() {
        readSource?.cancel()
        readSource = nil
        if masterFd >= 0 { close(masterFd); masterFd = -1 }
        if shellPid > 0 {
            kill(shellPid, SIGHUP)
            var status: Int32 = 0
            waitpid(shellPid, &status, WNOHANG)
            shellPid = 0
        }
    }

    func restartShellIfNeeded() {
        if masterFd < 0 {
            textView.string = ""
            lineBuffer = ""
            currentLineStart = 0
            pendingCR = false
            startShell()
        }
    }

    // MARK: - PTY I/O

    private func sendToShell(_ text: String) {
        guard masterFd >= 0 else { return }
        let bytes = Array(text.utf8)
        bytes.withUnsafeBufferPointer { ptr in
            guard let base = ptr.baseAddress else { return }
            _ = write(masterFd, base, ptr.count)
        }
    }

    private func processOutput(_ data: Data) {
        guard let raw = String(data: data, encoding: .utf8) else { return }

        var i = raw.startIndex

        while i < raw.endIndex {
            // Resolve pending CR when we see the next character
            if pendingCR {
                pendingCR = false
                if raw[i] == "\n" {
                    commitLine()
                    lineBuffer = ""
                    i = raw.index(after: i)
                    continue
                } else {
                    // Standalone \r → reset to beginning of line
                    lineBuffer = ""
                }
            }

            let ch = raw[i]

            // Escape sequences
            if ch == "\u{1B}" {
                let result = handleEscape(raw, from: i)
                i = result.end
                if result.clearScreen {
                    textView.string = ""
                    currentLineStart = 0
                    lineBuffer = ""
                }
                continue
            }

            switch ch {
            case "\n":
                commitLine()
                lineBuffer = ""
            case "\r":
                pendingCR = true
            case "\u{08}": // Backspace
                if !lineBuffer.isEmpty { lineBuffer.removeLast() }
            case "\u{07}": // BEL
                break
            default:
                if ch >= " " || ch == "\t" {
                    lineBuffer.append(ch)
                }
            }

            i = raw.index(after: i)
        }

        updateDisplayLine()
    }

    /// Parse and skip an escape sequence; returns whether it was a clear-screen.
    private func handleEscape(_ str: String, from start: String.Index) -> (end: String.Index, clearScreen: Bool) {
        var i = str.index(after: start)
        guard i < str.endIndex else { return (i, false) }

        switch str[i] {
        case "[": // CSI sequence
            i = str.index(after: i)
            var params = ""
            while i < str.endIndex {
                let c = str[i]
                i = str.index(after: i)
                if c >= "\u{40}" && c <= "\u{7E}" { // final byte
                    let isClear = (c == "J" && (params == "2" || params == "3"))
                    return (i, isClear)
                }
                params.append(c)
            }
        case "]": // OSC sequence
            i = str.index(after: i)
            while i < str.endIndex {
                if str[i] == "\u{07}" { return (str.index(after: i), false) }
                if str[i] == "\u{1B}" {
                    let next = str.index(after: i)
                    if next < str.endIndex && str[next] == "\\" {
                        return (str.index(after: next), false)
                    }
                }
                i = str.index(after: i)
            }
        default: // Single-char escape
            i = str.index(after: i)
        }
        return (i, false)
    }

    /// Commit the current line buffer as a finished line.
    private func commitLine() {
        let range = NSRange(location: currentLineStart, length: textView.string.count - currentLineStart)
        if range.length > 0 {
            textView.textStorage?.deleteCharacters(in: range)
        }
        let str = NSAttributedString(string: lineBuffer + "\n", attributes: [
            .font: termFont, .foregroundColor: W98.termText,
        ])
        textView.textStorage?.append(str)
        currentLineStart = textView.string.count
        textView.scrollToEndOfDocument(nil)
    }

    /// Update the display of the current (uncommitted) line.
    private func updateDisplayLine() {
        let range = NSRange(location: currentLineStart, length: textView.string.count - currentLineStart)
        if range.length > 0 {
            textView.textStorage?.deleteCharacters(in: range)
        }
        if !lineBuffer.isEmpty {
            let str = NSAttributedString(string: lineBuffer, attributes: [
                .font: termFont, .foregroundColor: W98.termText,
            ])
            textView.textStorage?.append(str)
        }
        textView.scrollToEndOfDocument(nil)
    }

    private func shellDidExit() {
        lineBuffer = ""
        currentLineStart = textView.string.count
        pendingCR = false
        appendText("\n[Shell exited]\n", color: W98.termText)
        readSource?.cancel()
        readSource = nil
        masterFd = -1
        shellPid = 0
    }

    private func terminalSize() -> winsize {
        let charW = termFont.maximumAdvancement.width
        let lineH = termFont.ascender - termFont.descender + termFont.leading
        let cols = max(40, Int(scrollView.frame.width / charW))
        let rows = max(10, Int(scrollView.frame.height / lineH))
        return winsize(ws_row: UInt16(rows), ws_col: UInt16(cols), ws_xpixel: 0, ws_ypixel: 0)
    }

    private func updateTerminalSize() {
        guard masterFd >= 0 else { return }
        var ws = terminalSize()
        _ = ioctl(masterFd, TIOCSWINSZ, &ws)
        if shellPid > 0 { kill(shellPid, SIGWINCH) }
    }

    // MARK: - Text output

    func appendText(_ text: String, color: NSColor) {
        let str = NSAttributedString(string: text, attributes: [
            .font: termFont,
            .foregroundColor: color,
        ])
        textView.textStorage?.append(str)
        textView.scrollToEndOfDocument(nil)
    }

    // MARK: - Computed layout rects

    private var titleBarRect: NSRect {
        NSRect(x: W98.border, y: bounds.height - W98.border - W98.titleH,
               width: bounds.width - 2 * W98.border, height: W98.titleH)
    }

    private var toolbarRect: NSRect {
        NSRect(x: W98.border, y: bounds.height - W98.border - W98.titleH - W98.toolbarH,
               width: bounds.width - 2 * W98.border, height: W98.toolbarH)
    }

    private var resizeGripRect: NSRect {
        NSRect(x: bounds.width - 16, y: 0, width: 16, height: 16)
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        let b = bounds

        W98.face.setFill()
        b.fill()

        W98.drawRaised(b)

        drawTitleBar(titleBarRect)

        drawToolbar(toolbarRect)

        let sunkenRect = NSRect(
            x: W98.border, y: W98.border,
            width: b.width - 2 * W98.border,
            height: b.height - 2 * W98.border - W98.titleH - W98.toolbarH
        )
        W98.drawSunken(sunkenRect)

        drawResizeGrip()
    }

    private func drawTitleBar(_ r: NSRect) {
        let gradient = NSGradient(starting: W98.titleStart, ending: W98.titleEnd)
        gradient?.draw(in: r, angle: 0)

        let iconRect = NSRect(x: r.minX + 3, y: r.minY + 3, width: 14, height: 14)
        drawConsoleIcon(iconRect)

        let titleStr = NSAttributedString(string: " C:\\CLAUDE", attributes: [
            .font: NSFont.boldSystemFont(ofSize: 11),
            .foregroundColor: NSColor.white,
        ])
        let textY = r.minY + (r.height - titleStr.size().height) / 2
        titleStr.draw(at: NSPoint(x: r.minX + 20, y: textY))

        let btnW: CGFloat = 16
        let btnH: CGFloat = 14
        let btnY = r.minY + (r.height - btnH) / 2

        closeBtnRect = NSRect(x: r.maxX - btnW - 2, y: btnY, width: btnW, height: btnH)
        maxBtnRect   = NSRect(x: closeBtnRect.minX - btnW - 2, y: btnY, width: btnW, height: btnH)
        minBtnRect   = NSRect(x: maxBtnRect.minX - btnW, y: btnY, width: btnW, height: btnH)

        W98.drawButton(closeBtnRect)
        W98.drawButton(maxBtnRect)
        W98.drawButton(minBtnRect)

        drawCloseGlyph(closeBtnRect)
        drawMaxGlyph(maxBtnRect)
        drawMinGlyph(minBtnRect)
    }

    private func drawConsoleIcon(_ r: NSRect) {
        W98.darkShadow.setFill()
        NSBezierPath(roundedRect: r, xRadius: 1, yRadius: 1).fill()
        let promptLine = NSAttributedString(string: ">_", attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 7, weight: .bold),
            .foregroundColor: W98.termText,
        ])
        promptLine.draw(at: NSPoint(x: r.minX + 2, y: r.minY + 2))
    }

    private func drawCloseGlyph(_ r: NSRect) {
        let p = NSBezierPath()
        let inset: CGFloat = 4
        p.move(to: NSPoint(x: r.minX + inset, y: r.maxY - inset))
        p.line(to: NSPoint(x: r.maxX - inset, y: r.minY + inset))
        p.move(to: NSPoint(x: r.maxX - inset, y: r.maxY - inset))
        p.line(to: NSPoint(x: r.minX + inset, y: r.minY + inset))
        W98.darkShadow.setStroke()
        p.lineWidth = 1.5
        p.stroke()
    }

    private func drawMaxGlyph(_ r: NSRect) {
        let g = r.insetBy(dx: 3, dy: 3)
        W98.darkShadow.setStroke()
        NSBezierPath(rect: g).stroke()
        let top = NSBezierPath()
        top.move(to: NSPoint(x: g.minX, y: g.maxY))
        top.line(to: NSPoint(x: g.maxX, y: g.maxY))
        top.lineWidth = 2
        top.stroke()
    }

    private func drawMinGlyph(_ r: NSRect) {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: r.minX + 4, y: r.minY + 3))
        p.line(to: NSPoint(x: r.maxX - 4, y: r.minY + 3))
        W98.darkShadow.setStroke()
        p.lineWidth = 2
        p.stroke()
    }

    private func drawToolbar(_ r: NSRect) {
        W98.highlight.setFill()
        NSRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1).fill()
        W98.shadow.setFill()
        NSRect(x: r.minX, y: r.maxY - 2, width: r.width, height: 1).fill()

        let ddRect = NSRect(x: r.minX + 4, y: r.minY + 4, width: 56, height: r.height - 8)
        W98.drawSunken(ddRect)
        W98.highlight.setFill()
        ddRect.insetBy(dx: 2, dy: 2).fill()

        let ddStr = NSAttributedString(string: "Auto", attributes: [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: NSColor.black,
        ])
        let ddY = ddRect.minY + (ddRect.height - ddStr.size().height) / 2
        ddStr.draw(at: NSPoint(x: ddRect.minX + 4, y: ddY))

        let arrowBtn = NSRect(x: ddRect.maxX, y: ddRect.minY, width: 16, height: ddRect.height)
        W98.drawButton(arrowBtn)
        let ax = arrowBtn.midX
        let ay = arrowBtn.midY
        let tri = NSBezierPath()
        tri.move(to: NSPoint(x: ax - 3, y: ay + 2))
        tri.line(to: NSPoint(x: ax + 3, y: ay + 2))
        tri.line(to: NSPoint(x: ax, y: ay - 2))
        tri.close()
        W98.darkShadow.setFill()
        tri.fill()
    }

    private func drawResizeGrip() {
        let bx = bounds.maxX - 13
        let by: CGFloat = 3
        for i in 0..<3 {
            for j in 0..<(3 - i) {
                let x = bx + CGFloat(i + j) * 4
                let y = by + CGFloat(i) * 4
                W98.highlight.setFill()
                NSRect(x: x, y: y + 1, width: 2, height: 2).fill()
                W98.shadow.setFill()
                NSRect(x: x + 1, y: y, width: 2, height: 2).fill()
            }
        }
    }

    // MARK: - Mouse handling

    override func mouseDown(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)

        if closeBtnRect.contains(loc) {
            parentWindow?.close()
            return
        }

        if maxBtnRect.contains(loc) {
            toggleMaximize()
            return
        }

        if minBtnRect.contains(loc) {
            parentWindow?.orderOut(nil)
            return
        }

        if resizeGripRect.contains(loc) {
            isResizing = true
            dragStart = NSEvent.mouseLocation
            frameAtDrag = parentWindow?.frame ?? .zero
            return
        }

        if titleBarRect.contains(loc) {
            isDragging = true
            dragStart = NSEvent.mouseLocation
            frameAtDrag = parentWindow?.frame ?? .zero
            return
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let win = parentWindow else { return }
        let current = NSEvent.mouseLocation

        if isDragging {
            win.setFrameOrigin(NSPoint(
                x: frameAtDrag.origin.x + (current.x - dragStart.x),
                y: frameAtDrag.origin.y + (current.y - dragStart.y)
            ))
        } else if isResizing {
            let dx = current.x - dragStart.x
            let dy = current.y - dragStart.y
            let newW = max(320, frameAtDrag.width + dx)
            let newH = max(200, frameAtDrag.height - dy)
            let newY = frameAtDrag.origin.y + frameAtDrag.height - newH
            win.setFrame(NSRect(x: frameAtDrag.origin.x, y: newY, width: newW, height: newH),
                         display: true)
        }
    }

    override func mouseUp(with event: NSEvent) {
        isDragging = false
        isResizing = false
    }

    private func toggleMaximize() {
        guard let win = parentWindow, let screen = win.screen ?? NSScreen.main else { return }
        if isMaximized {
            win.setFrame(restoreFrame, display: true, animate: true)
        } else {
            restoreFrame = win.frame
            win.setFrame(screen.visibleFrame, display: true, animate: true)
        }
        isMaximized.toggle()
    }
}
