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
@Test(arguments: [true, false]) func permissionBubbleStaysVisibleWithoutFocus(lost: Bool) {
    _ = NSApplication.shared
    let panel = AppDelegate().makePermissionBubble(lost: lost)
    defer { panel.orderOut(nil) }
    panel.orderFrontRegardless()
    #expect(panel.isVisible)
    #expect(!panel.hidesOnDeactivate)
    #expect(panel.level == .statusBar)
    let size = panel.frame.size
    #expect((260...360).contains(size.width))
    #expect(size.height >= 100)
}
