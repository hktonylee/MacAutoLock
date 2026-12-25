import AppKit

final class IdleAction: NSObject {
    private let defaults: UserDefaults
    private let defaultsKey: String
    private let executable: String
    private let arguments: [String]
    private var fired = false

    init(_ defaultsKey: String, executable: String, arguments: [String], defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.defaultsKey = defaultsKey
        self.executable = executable
        self.arguments = arguments
    }

    private var minutes: Int {
        get { defaults.integer(forKey: defaultsKey) }
        set { defaults.set(newValue, forKey: defaultsKey) }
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

    func run() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.terminationHandler = { process in
            if process.terminationStatus != 0 {
                NSLog("Idle action %@ exited with status %d", self.defaultsKey, process.terminationStatus)
            }
        }
        do {
            try process.run()
        } catch {
            NSLog("Could not launch idle action %@: %@", defaultsKey, error.localizedDescription)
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
    static let previewScript = """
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
