import Foundation
import Testing
@testable import MacAutoLock

@MainActor
@Test func usbRegistrationDoesNotReportExistingDevicesAsInsertions() {
    var events: [LockTrigger] = []
    let monitor = USBMonitor { events.append($0) }

    #expect(monitor.start())
    #expect(events.isEmpty)
}

@Test func usbIdentityUsesSerialOrFallsBackToPort() throws {
    func device(_ serial: String?, _ port: UInt32?) -> USBDevice? {
        USBDevice(vendor: 1, product: 2, serial: serial, location: port, name: nil)
    }
    let drive = try #require(device("123", 1))
    #expect(drive.id == device("123", 2)?.id)
    #expect(drive.id != device("456", 1)?.id)
    #expect(drive.name == "USB device 0001:0002")
    #expect(device(" ", 1)?.id == device(nil, 1)?.id)
    #expect(device(nil, 1)?.id != device(nil, 2)?.id)
    #expect(device(nil, 0) == nil)
    #expect(device(nil, nil) == nil)
    #expect(USBDevice(vendor: nil, product: 2, serial: "123", location: 1, name: nil) == nil)
}

@Test func usbFilteringPreservesMixedBatchesAndUnknownDevices() throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let hub = try #require(USBDevice(vendor: 1, product: 2, serial: nil, location: 3, name: "Hub"))
    let drive = try #require(USBDevice(vendor: 4, product: 5, serial: "6", location: 3, name: "Drive"))
    var events: [LockTrigger] = []
    let monitor = USBMonitor(defaults: defaults) { events.append($0) }
    monitor.ignoredDevices[hub.id] = hub.name
    let reopened = USBMonitor(defaults: try #require(UserDefaults(suiteName: suite))) { _ in }
    #expect(reopened.ignoredDevices == [hub.id: "Hub"])
    monitor.process([(1, hub)], .usbInserted, notify: false)
    #expect(monitor.connectedDevices == [hub.id: "Hub"])
    monitor.process([(1, nil)], .usbRemoved)
    monitor.process([(2, hub)], .usbInserted)
    monitor.process([(2, nil)], .usbRemoved)
    #expect(events.isEmpty)
    monitor.process([(3, hub), (4, drive)], .usbInserted)
    monitor.process([(4, nil), (3, nil)], .usbRemoved)
    #expect(monitor.connectedDevices.isEmpty)
    #expect(events == [.usbInserted, .usbRemoved])
    monitor.process([(nil, nil)], .usbInserted)
    monitor.process([(99, nil)], .usbRemoved)
    #expect(events == [.usbInserted, .usbRemoved, .usbInserted, .usbRemoved])
}
