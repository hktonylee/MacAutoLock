import Foundation
import Testing
@testable import MacAutoLock

@Test func reportsOnlyPhysicalConnectionChanges() {
    let hdmi = "HDMI"
    let usbC = "Port-USB-C@3/CIO/DisplayPort@0"
    var connections: Set<String>?
    var events: [LockTrigger] = []
    let monitor = DisplayMonitor(
        readConnections: { connections }, readHDMI: { nil }, defaults: UserDefaults(suiteName: UUID().uuidString)!
    ) { events.append($0) }

    monitor.sample()
    #expect(!monitor.isAvailable)
    connections = [hdmi]
    monitor.sample()
    monitor.sample()
    #expect(monitor.isAvailable)
    #expect(events.isEmpty)

    connections = [hdmi, usbC]
    monitor.sample()
    #expect(events.isEmpty)
    monitor.sample()
    #expect(events == [.displayAdded])

    // Resolution and arrangement changes keep the physical connections the same.
    monitor.sample()
    monitor.sample()
    #expect(events == [.displayAdded])

    connections = [usbC]
    monitor.sample()
    monitor.sample()
    #expect(events == [.displayAdded, .displayRemoved])
}

@Test func ignoresBriefHotPlugPulsesAndInterruptedReads() {
    var connections: Set<String>? = ["HDMI"]
    var events: [LockTrigger] = []
    let monitor = DisplayMonitor(
        readConnections: { connections }, readHDMI: { nil }, defaults: UserDefaults(suiteName: UUID().uuidString)!
    ) { events.append($0) }
    monitor.sample()

    connections = []
    monitor.sample()
    connections = ["HDMI"]
    monitor.sample()
    #expect(events.isEmpty)

    connections = []
    monitor.sample()
    connections = nil
    monitor.sample()
    connections = []
    monitor.sample()
    #expect(events.isEmpty)
    monitor.sample()
    #expect(events == [.displayRemoved])
}

@Test func detectsAMonitorSwapEvenWhenTheCountStaysTheSame() {
    var connections: Set<String> = ["HDMI"]
    var events: [LockTrigger] = []
    let monitor = DisplayMonitor(
        readConnections: { connections }, readHDMI: { nil }, defaults: UserDefaults(suiteName: UUID().uuidString)!
    ) { events.append($0) }
    monitor.sample()

    connections = ["Port-USB-C@2/DisplayPort"]
    monitor.sample()
    monitor.sample()
    #expect(events == [.displayAdded, .displayRemoved])
}

@Test func readsUSBCHotPlugAcrossDirectAndTunneledConnections() {
    let direct = "Port-USB-C@2/DisplayPort"
    let tunneled = "Port-USB-C@3/CIO/DisplayPort@0"
    let hdmi = "Port-HDMI@1/DisplayPort"
    #expect(DisplayMonitor.transportConnection(path: direct, hotPlug: "High", useHDMIFallback: false) == direct)
    #expect(DisplayMonitor.transportConnection(path: tunneled, hotPlug: "High", useHDMIFallback: false) == tunneled)
    #expect(DisplayMonitor.transportConnection(path: direct, hotPlug: "Low", useHDMIFallback: false) == nil)
    #expect(DisplayMonitor.transportConnection(path: nil, hotPlug: "High", useHDMIFallback: false) == nil)
    #expect(DisplayMonitor.transportConnection(path: "Port-Unknown/DisplayPort", hotPlug: "High", useHDMIFallback: true) == nil)
    #expect(DisplayMonitor.transportConnection(path: hdmi, hotPlug: "High", useHDMIFallback: false) == nil)
    #expect(DisplayMonitor.transportConnection(path: hdmi, hotPlug: "High", useHDMIFallback: true) == "HDMI")
}

@Test func parsesHDMIDisplayHints() {
    let id = UUID().uuidString
    #expect(HDMIDisplay(hints: nil) == nil)
    #expect(HDMIDisplay(hints: ["EDID UUID": ""]) == nil)
    #expect(HDMIDisplay(hints: ["EDID UUID": id])?.name == "HDMI display")
    #expect(HDMIDisplay(hints: ["EDID UUID": id, "ProductName": "TV"])?.name == "TV")
}

@Test func ignoredDisplayPersistsAndOnlySuppressesMatchingHDMIEvents() throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let id = UUID().uuidString
    let tv = try #require(HDMIDisplay(hints: ["EDID UUID": id, "ProductName": "TV"]))
    var device: HDMIDisplay? = tv
    var connections: Set<String> = ["HDMI"]
    var events: [LockTrigger] = []
    let monitor = DisplayMonitor(readConnections: { connections }, readHDMI: { device }, defaults: defaults) {
        events.append($0)
    }
    monitor.sample()
    #expect(monitor.hdmi == tv)
    monitor.ignoredHDMI[id] = tv.name
    monitor.sample()
    let reopened = DisplayMonitor(defaults: try #require(UserDefaults(suiteName: suite))) { _ in }
    #expect(reopened.ignoredHDMI == [id: "TV"])

    func settle(_ paths: Set<String>) {
        connections = paths
        monitor.sample()
        monitor.sample()
    }
    device = nil
    monitor.sample()
    settle([])
    #expect(monitor.hdmi == nil)
    settle(["HDMI"])
    device = tv
    monitor.sample()
    #expect(events.isEmpty)

    settle([])
    settle(["HDMI", "Port-USB-C@2/DisplayPort"])
    settle([])
    #expect(events == [.displayAdded, .displayRemoved])

    device = HDMIDisplay(hints: ["EDID UUID": UUID().uuidString, "ProductName": "TV"])
    settle(["HDMI"])
    settle([])
    #expect(events == [.displayAdded, .displayRemoved, .displayAdded, .displayRemoved])

    device = tv
    settle(["HDMI"])
    monitor.ignoredHDMI[id] = nil
    #expect(reopened.ignoredHDMI.isEmpty)
    #expect(events.count == 4)
    settle([])
    #expect(events.count == 5)
    #expect(events.last == .displayRemoved)
}

@Test(arguments: [2, 12])
func unidentifiedHDMIRemainsProtected(samples: Int) throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    var connections: Set<String> = []
    var events: [LockTrigger] = []
    let monitor = DisplayMonitor(readConnections: { connections }, readHDMI: { nil }, defaults: defaults) {
        events.append($0)
    }
    monitor.ignoredHDMI[UUID().uuidString] = "TV"
    monitor.sample()
    connections = ["HDMI"]
    for _ in 0..<samples { monitor.sample() }
    #expect(events == (samples == 2 ? [] : [.displayAdded]))
    connections = []
    monitor.sample()
    monitor.sample()
    #expect(events == [.displayAdded, .displayRemoved])
}
