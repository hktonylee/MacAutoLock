import AppKit
import CoreGraphics
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let triggers = LockTriggers(lock: ScreenLock.lock)
    private lazy var displays = DisplayMonitor(onChange: triggers.receive)
    private lazy var usb = USBMonitor(onChange: triggers.receive)
    private var usbAvailable = false
    private var monitoringActivity: NSObjectProtocol?

    private var statusItem: NSStatusItem?
    private var statusItemClicks = StatusItemClicks()
    private var settingsWindow: NSWindow?
    private var settingsStack: NSStackView?
    private let idlePreview = IdleAction(
        "idlePreviewMinutes", executable: "/usr/bin/osascript", arguments: ["-l", "JavaScript", "-e", IdleAction.previewScript]
    )
    private let idleDisplaySleep = IdleAction(
        "idleDisplaySleepMinutes", executable: "/usr/bin/pmset", arguments: ["displaysleepnow"]
    )
    private var pollTimer: Timer?
    private var permissionState = PermissionState()
    private var permissionBubble: NSPanel?
    private var permissionWarning: NSBox?
    private var loginCheckbox: NSButton?
    private var monitorStatus: NSTextField?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = menuBarIcon()
        item.button?.toolTip = "Double-click for Auto Lock settings"
        item.button?.target = self
        item.button?.action = #selector(statusItemClicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item

        monitoringActivity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Monitor hardware changes"
        )
        displays.start()
        usbAvailable = usb.start()
        DispatchQueue.main.async { self.checkPermission() }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.checkPermission()
            self?.checkIdleActions()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        pollTimer?.invalidate()
        if let monitoringActivity {
            ProcessInfo.processInfo.endActivity(monitoringActivity)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        refreshSettings()
    }

    @objc private func statusItemClicked() {
        guard let button = statusItem?.button else { return }
        let eventType = NSApp.currentEvent?.type
        let rightButtonPressed = NSEvent.pressedMouseButtons & (1 << 1) != 0
        if eventType == .rightMouseUp || rightButtonPressed {
            statusItemClicks = StatusItemClicks()
            let menu = NSMenu()
            let settings = menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
            settings.target = self
            let quit = menu.addItem(withTitle: "Quit Auto Lock", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            quit.target = NSApp
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button)
        } else if eventType == .leftMouseUp || eventType == .leftMouseDown {
            if statusItemClicks.registerClick(at: ProcessInfo.processInfo.systemUptime, interval: NSEvent.doubleClickInterval) {
                showSettings()
            } else if !CGPreflightPostEventAccess() {
                showPermissionBubble()
            }
        } else {
            statusItemClicks = StatusItemClicks()
            showSettings()
        }
    }

    @objc private func showSettings() {
        let window = settingsWindow ?? makeSettingsWindow()
        let firstOpen = settingsWindow == nil
        settingsWindow = window
        refreshSettings()
        if firstOpen { window.center() }
        let pointer = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }),
           window.screen != screen {
            let frame = screen.visibleFrame
            window.setFrameOrigin(NSPoint(
                x: frame.midX - window.frame.width / 2,
                y: frame.midY - window.frame.height / 2
            ))
        }
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        window.makeKeyAndOrderFront(nil)
        if !NSApp.isActive {
            window.orderFrontRegardless()
        }
    }

    private func makeSettingsWindow() -> NSWindow {
        let width: CGFloat = 390
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: 345),
            styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        window.title = "Auto Lock Settings"
        window.isReleasedWhenClosed = false
        window.collectionBehavior = .moveToActiveSpace

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        settingsStack = stack

        let warning = makePermissionWarning(textWidth: width - 100)
        permissionWarning = warning
        stack.addArrangedSubview(warning)
        warning.widthAnchor.constraint(equalToConstant: width - 44).isActive = true
        stack.setCustomSpacing(20, after: warning)

        let heading = NSTextField(labelWithString: "Lock screen when")
        heading.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        stack.addArrangedSubview(heading)
        stack.setCustomSpacing(12, after: heading)

        for (index, trigger) in LockTrigger.allCases.enumerated() {
            let checkbox = NSButton(checkboxWithTitle: trigger.title, target: self, action: #selector(updateTrigger(_:)))
            checkbox.tag = index
            checkbox.state = triggers[trigger] ? .on : .off
            stack.addArrangedSubview(checkbox)
        }

        func addDivider() {
            let divider = NSBox()
            divider.boxType = .separator
            stack.addArrangedSubview(divider)
            divider.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            stack.setCustomSpacing(14, after: divider)
        }

        addDivider()
        for devices in [DevicesView(kind: "HDMI", monitor: displays), DevicesView(kind: "USB", monitor: usb)] {
            stack.addArrangedSubview(devices)
            devices.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            addDivider()
        }

        for (title, action) in [
            ("Screen saver preview after idle", idlePreview),
            ("Display sleep after idle", idleDisplaySleep)
        ] {
            let row = NSStackView(views: [NSTextField(labelWithString: title), action.makePicker()])
            row.alignment = .firstBaseline
            stack.addArrangedSubview(row)
        }
        addDivider()

        let login = NSButton(checkboxWithTitle: "Open at Login", target: self, action: #selector(updateLogin(_:)))
        loginCheckbox = login
        stack.addArrangedSubview(login)

        let status = NSTextField(wrappingLabelWithString: "")
        status.textColor = .secondaryLabelColor
        status.preferredMaxLayoutWidth = width - 44
        monitorStatus = status
        stack.addArrangedSubview(status)

        if let content = window.contentView {
            content.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
                stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
                stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 22)
            ])
        }
        return window
    }

    private func checkIdleActions() {
        guard CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .init(rawValue: ~0)!)
        let shouldPreview = idlePreview.shouldStart(after: idle)
        if idleDisplaySleep.shouldStart(after: idle) {
            idleDisplaySleep.run()
        } else if shouldPreview {
            idlePreview.run()
        }
    }

    private func checkPermission() {
        guard let change = permissionState.update(granted: CGPreflightPostEventAccess()) else { return }
        refreshSettings()
        switch change {
        case .granted:
            permissionBubble?.orderOut(nil)
            permissionBubble = nil
        case .missing, .lost:
            showPermissionBubble(lost: change == .lost)
        }
    }

    private func showPermissionBubble(lost: Bool = false) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
                ?? NSScreen.main else { return }
        let panel = permissionBubble ?? makePermissionBubble(lost: lost)
        permissionBubble = panel
        let frame = screen.visibleFrame
        panel.setFrameTopLeftPoint(NSPoint(x: frame.maxX - panel.frame.width - 12, y: frame.maxY - 12))
        panel.orderFrontRegardless()
    }

    func makePermissionBubble(lost: Bool) -> NSPanel {
        let title = lost ? "Lock permission lost" : "Permission required to lock"
        let warning = makePermissionWarning(textWidth: 240, title: title)
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: warning.fittingSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        warning.fillColor = .windowBackgroundColor
        panel.contentView = warning
        return panel
    }

    private func makePermissionWarning(textWidth: CGFloat, title: String = "Permission required to lock") -> NSBox {
        let pane: String
        if #available(macOS 27.3, *) {
            pane = "System & App Protection Override"
        } else if #available(macOS 27, *) {
            pane = "Device Control and Data Access"
        } else {
            pane = "Accessibility"
        }

        let title = NSTextField(labelWithString: title)
        title.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        let message = NSTextField(wrappingLabelWithString:
            "Auto Lock can’t lock your screen. In \(pane), enable Auto Lock or click + to add Auto Lock.app."
        )
        message.preferredMaxLayoutWidth = textWidth
        let button = NSButton(title: "Open Privacy & Security…", target: self, action: #selector(requestPermission))
        let instructions = NSStackView(views: [title, message, button])
        instructions.orientation = .vertical
        instructions.alignment = .leading
        instructions.spacing = 5
        instructions.setCustomSpacing(10, after: message)

        let image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)
        let symbol = NSImageView(image: image ?? NSImage())
        symbol.contentTintColor = .systemOrange
        symbol.symbolConfiguration = .init(pointSize: 15, weight: .regular)
        let row = NSStackView(views: [symbol, instructions])
        row.orientation = .horizontal
        row.alignment = .top
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false

        let box = NSBox()
        box.boxType = .custom
        box.borderWidth = 0
        box.cornerRadius = 10
        box.contentViewMargins = .zero
        box.fillColor = NSColor.systemOrange.withAlphaComponent(0.10)
        if let content = box.contentView {
            content.addSubview(row)
            NSLayoutConstraint.activate([
                row.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 13),
                row.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -13),
                row.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
                row.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12)
            ])
        }
        return box
    }

    private func refreshSettings() {
        guard let settingsWindow, let settingsStack, let content = settingsWindow.contentView else { return }
        permissionWarning?.isHidden = CGPreflightPostEventAccess()
        let loginStatus = SMAppService.mainApp.status
        loginCheckbox?.state = loginStatus == .enabled || loginStatus == .requiresApproval ? .on : .off

        var messages: [String] = []
        if !displays.isAvailable { messages.append("Monitor detection unavailable.") }
        if !usbAvailable { messages.append("USB monitoring unavailable.") }
        if loginStatus == .requiresApproval { messages.append("Approve Open at Login in System Settings.") }
        monitorStatus?.stringValue = messages.joined(separator: "\n")
        monitorStatus?.isHidden = messages.isEmpty

        content.layoutSubtreeIfNeeded()
        let size = NSSize(width: content.bounds.width, height: ceil(settingsStack.fittingSize.height) + 44)
        var frame = settingsWindow.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: settingsWindow.frame.minX, y: settingsWindow.frame.maxY - frame.height)
        settingsWindow.setFrame(frame, display: true)
    }

    @objc private func updateTrigger(_ sender: NSButton) {
        triggers[LockTrigger.allCases[sender.tag]] = sender.state == .on
    }

    @objc private func updateLogin(_ sender: NSButton) {
        let service = SMAppService.mainApp
        do {
            if sender.state == .on {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            if service.status != .requiresApproval, let settingsWindow {
                NSAlert(error: error).beginSheetModal(for: settingsWindow)
            }
        }
        if sender.state == .on, service.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
        refreshSettings()
    }

    @objc private func requestPermission() {
        permissionBubble?.orderOut(nil)
        if !CGRequestPostEventAccess(),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        refreshSettings()
    }
}

struct StatusItemClicks {
    private var previousClick: TimeInterval?

    mutating func registerClick(at time: TimeInterval, interval: TimeInterval) -> Bool {
        // MenuBarAgent can deliver each press as a separate single click on macOS 27.
        if let previousClick, time - previousClick <= interval {
            self.previousClick = nil
            return true
        }
        previousClick = time
        return false
    }
}

struct PermissionState {
    enum Change { case granted, missing, lost }

    private var previous: Bool?

    mutating func update(granted: Bool) -> Change? {
        guard previous != granted else { return nil }
        defer { previous = granted }
        if granted { return .granted }
        return previous == true ? .lost : .missing
    }
}
