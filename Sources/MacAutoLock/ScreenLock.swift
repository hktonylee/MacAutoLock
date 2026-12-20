import Carbon.HIToolbox
import CoreGraphics

enum ScreenLock {
    static func lock() {
        guard CGPreflightPostEventAccess(),
              let source = CGEventSource(stateID: .privateState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_Q), keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_Q), keyDown: false)
        else { return }

        keyDown.flags = [.maskControl, .maskCommand]
        keyUp.flags = keyDown.flags
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}
