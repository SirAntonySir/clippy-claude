import AppKit

class SettingsWindow: NSWindow, NSTableViewDataSource, NSTableViewDelegate {
    private var settings: ClippySettings
    private let allAnimations: [String]
    private let toolKeys: [String]

    private let toolTable = NSTableView()
    private let speechField = NSTextField()
    private var animCheckboxes: [NSButton] = []
    private var ttyToggle: NSButton!

    var onSave: ((ClippySettings) -> Void)?

    /// Display names for keys that aren't self-explanatory.
    private static let displayNames: [String: String] = [
        "notification": "notification",
        "user_prompt": "user prompt",
        "stop_end_turn": "stop: end turn",
        "stop_tool_use": "stop: tool use",
        "stop_max_tokens": "stop: max tokens",
        "stop_default": "stop: other",
        "tty_typing": "tty: typing",
    ]

    /// Section headers inserted before separator positions.
    private static let sectionHeaders: [Int: String] = {
        var headers: [Int: String] = [:]
        let keys = SettingsManager.toolKeyOrder
        // Find separator indices and label the section after them
        var sepIndex = 0
        for (i, key) in keys.enumerated() {
            if key.isEmpty {
                sepIndex += 1
                if sepIndex == 1 { headers[i] = "Events" }
                else if sepIndex == 2 { headers[i] = "Keyboard" }
            }
        }
        return headers
    }()

    init(settings: ClippySettings, allAnimations: [String]) {
        self.settings = settings
        self.allAnimations = allAnimations
        self.toolKeys = SettingsManager.toolKeyOrder

        let frame = NSRect(x: 200, y: 200, width: 580, height: 480)
        super.init(contentRect: frame,
                   styleMask: [.titled, .closable, .miniaturizable],
                   backing: .buffered, defer: false)

        title = "ClippyClaude Settings"
        isReleasedWhenClosed = false
        minSize = NSSize(width: 520, height: 400)

        let container = NSView(frame: NSRect(origin: .zero, size: frame.size))
        contentView = container

        setupToolList(in: container)
        setupDetailPanel(in: container)
        setupButtons(in: container)
        setupTTYSection(in: container)

        // Select first non-separator row
        toolTable.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        selectTool(at: 0)
    }

    // MARK: - Tool list (left panel)

    private func setupToolList(in container: NSView) {
        let label = NSTextField(labelWithString: "Actions:")
        label.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        label.frame = NSRect(x: 16, y: 430, width: 140, height: 16)
        container.addSubview(label)

        let scrollView = NSScrollView(frame: NSRect(x: 16, y: 60, width: 170, height: 368))
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .bezelBorder

        toolTable.dataSource = self
        toolTable.delegate = self
        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("tool"))
        col.title = ""
        col.width = 150
        toolTable.addTableColumn(col)
        toolTable.headerView = nil
        toolTable.rowHeight = 20
        toolTable.intercellSpacing = NSSize(width: 0, height: 1)

        scrollView.documentView = toolTable
        container.addSubview(scrollView)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { toolKeys.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let key = toolKeys[row]

        // Separator row → section header
        if key.isEmpty {
            let id = NSUserInterfaceItemIdentifier("SectionCell")
            let cell = (tableView.makeView(withIdentifier: id, owner: nil) as? NSTextField)
                ?? {
                    let tf = NSTextField(labelWithString: "")
                    tf.identifier = id
                    tf.font = NSFont.systemFont(ofSize: 10, weight: .bold)
                    tf.textColor = .secondaryLabelColor
                    return tf
                }()
            cell.stringValue = "  \u{2014} " + (Self.sectionHeaders[row] ?? "") + " \u{2014}"
            return cell
        }

        let id = NSUserInterfaceItemIdentifier("ToolCell")
        let cell = (tableView.makeView(withIdentifier: id, owner: nil) as? NSTextField)
            ?? {
                let tf = NSTextField(labelWithString: "")
                tf.identifier = id
                tf.font = NSFont.systemFont(ofSize: 12)
                return tf
            }()
        cell.stringValue = "  " + (Self.displayNames[key] ?? key)
        return cell
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        !toolKeys[row].isEmpty
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = toolTable.selectedRow
        guard row >= 0, !toolKeys[row].isEmpty else { return }
        commitCurrentEdits()
        selectTool(at: row)
    }

    private var currentToolKey: String?

    private func selectTool(at index: Int) {
        let key = toolKeys[index]
        guard !key.isEmpty else { return }
        currentToolKey = key
        let mapping = settings.toolMappings[key] ?? ToolMapping(animations: [], speech: "")

        speechField.stringValue = mapping.speech

        let activeSet = Set(mapping.animations)
        for cb in animCheckboxes {
            cb.state = activeSet.contains(cb.title) ? .on : .off
        }
    }

    private func commitCurrentEdits() {
        guard let key = currentToolKey else { return }
        let speech = speechField.stringValue
        let anims = animCheckboxes.filter { $0.state == .on }.map { $0.title }
        settings.toolMappings[key] = ToolMapping(animations: anims, speech: speech)
    }

    // MARK: - Detail panel (right side)

    private func setupDetailPanel(in container: NSView) {
        let speechLabel = NSTextField(labelWithString: "Speech bubble text:")
        speechLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        speechLabel.frame = NSRect(x: 206, y: 430, width: 200, height: 16)
        container.addSubview(speechLabel)

        speechField.frame = NSRect(x: 206, y: 404, width: 350, height: 22)
        speechField.font = NSFont.systemFont(ofSize: 12)
        speechField.isBordered = true
        speechField.bezelStyle = .roundedBezel
        speechField.isEditable = true
        speechField.placeholderString = "{message} or {tool} are replaced at runtime"
        container.addSubview(speechField)

        let animLabel = NSTextField(labelWithString: "Animation pool:")
        animLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        animLabel.frame = NSRect(x: 206, y: 380, width: 160, height: 16)
        container.addSubview(animLabel)

        let scrollView = NSScrollView(frame: NSRect(x: 206, y: 60, width: 350, height: 318))
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .bezelBorder

        let docView = NSView()
        let cbHeight: CGFloat = 20
        let totalHeight = CGFloat(allAnimations.count) * cbHeight
        docView.frame = NSRect(x: 0, y: 0, width: 330, height: totalHeight)

        for (i, animName) in allAnimations.enumerated() {
            let cb = NSButton(checkboxWithTitle: animName, target: nil, action: nil)
            cb.font = NSFont.systemFont(ofSize: 11)
            let y = totalHeight - CGFloat(i + 1) * cbHeight
            cb.frame = NSRect(x: 8, y: y, width: 310, height: cbHeight)
            docView.addSubview(cb)
            animCheckboxes.append(cb)
        }

        scrollView.documentView = docView
        container.addSubview(scrollView)
    }

    // MARK: - TTY Listener section

    private func setupTTYSection(in container: NSView) {
        ttyToggle = NSButton(checkboxWithTitle: "Keyboard listener (react to typing in terminals)", target: nil, action: nil)
        ttyToggle.font = NSFont.systemFont(ofSize: 11)
        ttyToggle.frame = NSRect(x: 206, y: 34, width: 350, height: 20)
        ttyToggle.state = settings.ttyListenerEnabled ? .on : .off
        container.addSubview(ttyToggle)
    }

    // MARK: - Buttons

    private func setupButtons(in container: NSView) {
        let saveBtn = NSButton(title: "Save", target: self, action: #selector(doSave))
        saveBtn.bezelStyle = .rounded
        saveBtn.keyEquivalent = "\r"
        saveBtn.frame = NSRect(x: 486, y: 4, width: 70, height: 26)
        container.addSubview(saveBtn)

        let cancelBtn = NSButton(title: "Cancel", target: self, action: #selector(doCancel))
        cancelBtn.bezelStyle = .rounded
        cancelBtn.keyEquivalent = "\u{1b}"
        cancelBtn.frame = NSRect(x: 410, y: 4, width: 70, height: 26)
        container.addSubview(cancelBtn)

        let resetBtn = NSButton(title: "Reset Defaults", target: self, action: #selector(doReset))
        resetBtn.bezelStyle = .rounded
        resetBtn.frame = NSRect(x: 16, y: 4, width: 120, height: 26)
        container.addSubview(resetBtn)
    }

    @objc private func doSave() {
        commitCurrentEdits()
        settings.ttyListenerEnabled = ttyToggle.state == .on
        onSave?(settings)
        close()
    }

    @objc private func doCancel() {
        close()
    }

    @objc private func doReset() {
        settings = SettingsManager.defaults()
        if let key = currentToolKey, let idx = toolKeys.firstIndex(of: key) {
            selectTool(at: idx)
        }
        ttyToggle.state = settings.ttyListenerEnabled ? .on : .off
    }
}
