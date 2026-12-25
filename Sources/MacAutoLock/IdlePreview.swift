import AppKit

final class IdlePreview: NSObject {
    private let defaults: UserDefaults
    private var fired = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var minutes: Int {
        get { defaults.integer(forKey: "idlePreviewMinutes") }
        set { defaults.set(newValue, forKey: "idlePreviewMinutes") }
    }

    func makePicker() -> NSPopUpButton {
        let picker = NSPopUpButton()
        for delay in [0, 1, 2, 5, 10, 15, 30] {
            picker.addItem(withTitle: delay == 0 ? "Off" : "\(delay) min")
            picker.lastItem?.tag = delay
        }
        picker.selectItem(withTag: minutes)
        picker.target = self
        picker.action = #selector(updateDelay(_:))
        return picker
    }

    @objc private func updateDelay(_ sender: NSPopUpButton) {
        minutes = sender.selectedTag()
        fired = false
    }

    func check() {
        guard minutes > 0, CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .init(rawValue: ~0)!)
        guard shouldStart(after: idle) else { return }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", Self.script]
        do {
            try process.run()
        } catch {
            NSLog("Could not launch screen saver preview: %@", error.localizedDescription)
        }
    }

    func shouldStart(after idle: TimeInterval) -> Bool {
        guard minutes > 0, idle >= TimeInterval(minutes) * 60 else {
            fired = false
            return false
        }
        guard !fired else { return false }
        fired = true
        return true
    }

    // Same full-screen Preview action as +start_screensaver.
    static let script = """
    ObjC.import('ScreenSaver');
    const controller = $.ScreenSaverController.controller;
    if (!controller.screenSaverIsRunning) {
        const options = $.NSDictionary.dictionaryWithObjectForKey(
            $.NSNumber.numberWithBool(true), $('ScreenSaverPreview')
        );
        controller.screenSaverStartNowWithOptions(options);
        if (!controller.screenSaverIsRunning) {
            throw new Error('Could not start the screen saver preview.');
        }
    }
    """
}
