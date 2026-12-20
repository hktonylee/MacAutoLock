import AppKit

protocol DeviceList: AnyObject {
    var connectedDevices: [String: String] { get }
    var ignoredDevices: [String: String] { get set }
}

extension USBMonitor: DeviceList {}

extension DisplayMonitor: DeviceList {
    var connectedDevices: [String: String] {
        guard let hdmi else { return [:] }
        return [hdmi.id: hdmi.name]
    }

    var ignoredDevices: [String: String] {
        get { ignoredHDMI }
        set { ignoredHDMI = newValue }
    }
}

final class DevicesView: NSStackView, NSTableViewDataSource, NSTableViewDelegate {
    private let monitor: DeviceList
    private let kind: String
    private var rows: [(key: String, value: String)] = []
    let table = NSTableView()
    let removeButton = NSButton()
    private let empty = NSTextField(labelWithString: "No ignored devices")

    init(kind: String, monitor: DeviceList) {
        self.kind = kind
        self.monitor = monitor
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 6

        let heading = NSTextField(labelWithString: "\(kind) Devices")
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
        table.setAccessibilityLabel("Ignored \(kind) devices")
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
            (addButton, "plus", "Add \(kind) device", #selector(showPicker(_:))),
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

    private func sortedDevices(_ devices: [String: String]) -> [(key: String, value: String)] {
        let counts = devices.values.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        return devices.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.map { id, name in
            (id, counts[name] == 1 ? name : "\(name) · \(id.suffix(6))")
        }
    }

    private func reload() {
        rows = sortedDevices(monitor.ignoredDevices)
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
        let devices = monitor.connectedDevices
        let ignored = monitor.ignoredDevices
        if devices.isEmpty {
            menu.addItem(withTitle: "No \(kind) device identified", action: nil, keyEquivalent: "")
        }
        for (id, title) in sortedDevices(devices) {
            if ignored[id] != nil {
                menu.addItem(withTitle: "\(title) (already ignored)", action: nil, keyEquivalent: "")
            } else {
                let item = menu.addItem(withTitle: title, action: #selector(addDevice(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = id
                item.toolTip = id
            }
        }
        return menu
    }

    @objc func addDevice(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, let name = monitor.connectedDevices[id] else { return }
        monitor.ignoredDevices[id] = name
        reload()
    }

    @objc func removeSelected() {
        guard rows.indices.contains(table.selectedRow) else { return }
        monitor.ignoredDevices[rows[table.selectedRow].key] = nil
        reload()
    }
}
