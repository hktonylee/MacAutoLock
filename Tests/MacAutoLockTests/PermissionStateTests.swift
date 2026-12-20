import AppKit
import Testing
@testable import MacAutoLock

@Test func missingPermissionWarnsOnceAtLaunch() {
    var state = PermissionState()
    #expect(state.update(granted: false) == .missing)
    #expect(state.update(granted: false) == nil)
    #expect(state.update(granted: true) == .granted)
}

@Test func permissionLossWarnsOnceUntilRestored() {
    var state = PermissionState()
    #expect(state.update(granted: true) == .granted)
    #expect(state.update(granted: true) == nil)
    #expect(state.update(granted: false) == .lost)
    #expect(state.update(granted: false) == nil)
    #expect(state.update(granted: true) == .granted)
    #expect(state.update(granted: false) == .lost)
}

@MainActor
@Test func permissionBubbleFitsWarningAndAction() {
    _ = NSApplication.shared
    let warning = AppDelegate().makePermissionWarning(textWidth: 240, title: "Lock permission lost")
    let size = warning.fittingSize
    #expect((260...360).contains(size.width))
    #expect(size.height >= 100)
}
