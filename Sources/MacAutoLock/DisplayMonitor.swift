import Foundation
import IOKit

final class DisplayMonitor {
    private let readConnections: () -> Set<String>?
    private let onChange: (LockTrigger) -> Void
    private var connectedDisplays: Set<String>?
    private var lastSample: Set<String>?
    private var timer: Timer?

    var isAvailable: Bool { connectedDisplays != nil }

    init(
        readConnections: @escaping () -> Set<String>? = DisplayMonitor.readConnectedDisplays,
        onChange: @escaping (LockTrigger) -> Void
    ) {
        self.readConnections = readConnections
        self.onChange = onChange
    }

    func start() {
        sample()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.sample()
        }
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    deinit {
        timer?.invalidate()
    }

    func sample() {
        let previousSample = lastSample
        lastSample = readConnections()
        guard let current = lastSample else { return }
        guard let previous = connectedDisplays else {
            connectedDisplays = current
            return
        }

        // Require two consecutive samples to ignore brief hot-plug pulses.
        guard current == previousSample, current != previous else { return }
        connectedDisplays = current
        if !current.isSubset(of: previous) {
            onChange(.displayAdded)
        }
        if !previous.isSubset(of: current) {
            onChange(.displayRemoved)
        }
    }

    static func readConnectedDisplays() -> Set<String>? {
        let hdmiPort = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleHDMIPortController"))
        let hdmiHotPlug: Bool?
        if hdmiPort != IO_OBJECT_NULL {
            hdmiHotPlug = property("HDMI_HPD", on: hdmiPort) as? Bool
            IOObjectRelease(hdmiPort)
        } else {
            hdmiHotPlug = nil
        }

        var iterator: io_iterator_t = IO_OBJECT_NULL
        let result = IOServiceGetMatchingServices(
            kIOMainPortDefault, IOServiceMatching("IOPortTransportStateDisplayPort"), &iterator
        )
        guard result == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }

        var displays: Set<String> = []
        if hdmiHotPlug == true {
            displays.insert("HDMI")
        }

        // Read the physical hot-plug state, independent of modes and virtual displays.
        while case let transport = IOIteratorNext(iterator), transport != IO_OBJECT_NULL {
            defer { IOObjectRelease(transport) }
            if let path = transportConnection(
                path: property("TransportDescription", on: transport) as? String,
                hotPlug: property("HPD_StateDescription", on: transport) as? String,
                useHDMIFallback: hdmiHotPlug == nil
            ) {
                displays.insert(path)
            }
        }
        return displays
    }

    static func transportConnection(path: String?, hotPlug: String?, useHDMIFallback: Bool) -> String? {
        guard let path, hotPlug == "High" else { return nil }
        if path.hasPrefix("Port-USB-C@") { return path }
        if useHDMIFallback, path.hasPrefix("Port-HDMI@") { return "HDMI" }
        return nil
    }

    private static func property(_ name: String, on entry: io_registry_entry_t) -> CFTypeRef? {
        IORegistryEntryCreateCFProperty(entry, name as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
