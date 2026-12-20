import Testing
@testable import MacAutoLock

@MainActor
@Test func usbRegistrationDoesNotReportExistingDevicesAsInsertions() {
    var events: [LockTrigger] = []
    let monitor = USBMonitor { events.append($0) }

    #expect(monitor.start())
    #expect(events.isEmpty)
}
