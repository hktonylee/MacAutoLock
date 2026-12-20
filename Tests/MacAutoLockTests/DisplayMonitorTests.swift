import Testing
@testable import MacAutoLock

@Test func reportsOnlyPhysicalConnectionChanges() {
    let hdmi = "HDMI"
    let usbC = "Port-USB-C@3/CIO/DisplayPort@0"
    var connections: Set<String>?
    var events: [LockTrigger] = []
    let monitor = DisplayMonitor(readConnections: { connections }) { events.append($0) }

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
    let monitor = DisplayMonitor(readConnections: { connections }) { events.append($0) }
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
    let monitor = DisplayMonitor(readConnections: { connections }) { events.append($0) }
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
