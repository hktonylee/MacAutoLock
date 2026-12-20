import AppKit

final class HDMIDevicesView: NSStackView, NSTableViewDataSource, NSTableViewDelegate {
    private let displays: DisplayMonitor
    private var rows: [(key: String, value: String)] = []
    let table = NSTableView()
    let removeButton = NSButton()
    private let empty = NSTextField(labelWithString: "No ignored devices")

    init(displays: DisplayMonitor) {
        self.displays = displays
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 6

        let heading = NSTextField(labelWithString: "HDMI Devices")
        heading.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        addArrangedSubview(heading)
        let label = NSTextField(labelWithString: "Ignored devices")
        addArrangedSubview(label)

        let scroll = NSScrollView()
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        table.headerView = nil
        table.rowHeight = 24
        table.style = .fullWidth
        table.addTableColumn(NSTableColumn(identifier: .init("device")))
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.setAccessibilityLabel(label.stringValue)
        table.dataSource = self
        table.delegate = self
        scroll.documentView = table
        let list = NSView()
        addArrangedSubview(list)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        list.addSubview(scroll)

        empty.textColor = .secondaryLabelColor
        empty.translatesAutoresizingMaskIntoConstraints = false
        list.addSubview(empty)
        NSLayoutConstraint.activate([
            list.widthAnchor.constraint(equalTo: widthAnchor),
            scroll.leadingAnchor.constraint(equalTo: list.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: list.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: list.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: list.bottomAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 80),
            empty.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            empty.centerYAnchor.constraint(equalTo: scroll.centerYAnchor)
        ])

        let addButton = NSButton()
        for (button, symbol, title, action) in [
            (addButton, "plus", "Add HDMI device", #selector(showPicker(_:))),
            (removeButton, "minus", "Remove selected device", #selector(removeSelected))
        ] {
            button.bezelStyle = .smallSquare
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            button.imagePosition = .imageOnly
            button.toolTip = title
            button.target = self
            button.action = action
            button.heightAnchor.constraint(equalToConstant: 22).isActive = true
            button.widthAnchor.constraint(equalToConstant: 28).isActive = true
        }
        let buttons = NSStackView(views: [addButton, removeButton])
        buttons.spacing = 0
        addArrangedSubview(buttons)
        reload()
    }

    required init?(coder: NSCoder) { nil }

    private func reload() {
        rows = displays.ignoredHDMI.sorted { ($0.value, $0.key) < ($1.value, $1.key) }
        table.deselectAll(nil)
        table.reloadData()
        empty.isHidden = !rows.isEmpty
        removeButton.isEnabled = false
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let (id, name) = rows[row]
        let label = NSTextField(labelWithString: name)
        label.toolTip = id
        label.lineBreakMode = .byTruncatingTail
        return label
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        removeButton.isEnabled = table.selectedRow >= 0
    }

    @objc private func showPicker(_ sender: NSButton) {
        pickerMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
    }

    func pickerMenu() -> NSMenu {
        let menu = NSMenu()
        guard let device = displays.hdmi else {
            menu.addItem(withTitle: "No HDMI display identified", action: nil, keyEquivalent: "")
            return menu
        }
        if displays.ignoredHDMI[device.id] != nil {
            menu.addItem(withTitle: "\(device.name) (already ignored)", action: nil, keyEquivalent: "")
        } else {
            let item = menu.addItem(withTitle: device.name, action: #selector(addDevice(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = device.id
        }
        return menu
    }

    @objc func addDevice(_ sender: NSMenuItem) {
        guard let device = displays.hdmi, device.id == sender.representedObject as? String else { return }
        displays.ignoredHDMI[device.id] = device.name
        reload()
    }

    @objc func removeSelected() {
        guard rows.indices.contains(table.selectedRow) else { return }
        displays.ignoredHDMI[rows[table.selectedRow].key] = nil
        reload()
    }
}
