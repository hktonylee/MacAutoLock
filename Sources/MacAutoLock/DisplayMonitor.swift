import Foundation
import IOKit

struct HDMIDisplay: Equatable {
    let id: String
    let name: String

    init?(hints: [String: Any]?) {
        guard let id = hints?["EDID UUID"] as? String, UUID(uuidString: id) != nil else { return nil }
        self.id = id
        self.name = hints?["ProductName"] as? String ?? "HDMI display"
    }
}

final class DisplayMonitor {
    private let readHDMI: () -> HDMIDisplay?
    private let defaults: UserDefaults
    private(set) var hdmi: HDMIDisplay?
    private var remainingHDMISamples = 0

    var ignoredHDMI: [String: String] {
        get { defaults.dictionary(forKey: "ignoredHDMI") as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: "ignoredHDMI") }
    }

    private let readConnections: () -> Set<String>?
    private let onChange: (LockTrigger) -> Void
    private var connectedDisplays: Set<String>?
    private var lastSample: Set<String>?
    private var timer: Timer?

    var isAvailable: Bool { connectedDisplays != nil }

    init(
        readConnections: @escaping () -> Set<String>? = DisplayMonitor.readConnectedDisplays,
        readHDMI: @escaping () -> HDMIDisplay? = DisplayMonitor.readHDMIDisplay,
        defaults: UserDefaults = .standard,
        onChange: @escaping (LockTrigger) -> Void
    ) {
        self.readHDMI = readHDMI
        self.defaults = defaults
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
            hdmi = current.contains("HDMI") ? readHDMI() : nil
            return
        }

        // Require two consecutive samples to ignore brief hot-plug pulses.
        guard current == previousSample else { return }
        connectedDisplays = current
        var added = current.subtracting(previous)
        var removed = previous.subtracting(current)

        if current.contains("HDMI") {
            // Keep the last known identity through teardown, when display hints disappear.
            hdmi = readHDMI() ?? hdmi
            if added.contains("HDMI"), hdmi == nil, !ignoredHDMI.isEmpty {
                // Wait up to two seconds for EDID before reporting an unknown device.
                remainingHDMISamples = 8
            }
        } else if removed.contains("HDMI") {
            if isIgnored { removed.remove("HDMI") }
            hdmi = nil
        }

        if remainingHDMISamples > 0 {
            remainingHDMISamples -= 1
            if hdmi != nil || remainingHDMISamples == 0 || removed.contains("HDMI") {
                remainingHDMISamples = 0
                added.insert("HDMI")
            } else {
                added.remove("HDMI")
            }
        }
        if added.contains("HDMI"), isIgnored { added.remove("HDMI") }
        if !added.isEmpty {
            onChange(.displayAdded)
        }
        if !removed.isEmpty {
            onChange(.displayRemoved)
        }
    }

    private var isIgnored: Bool {
        guard let hdmi else { return false }
        return ignoredHDMI[hdmi.id] != nil
    }

    static func readHDMIDisplay() -> HDMIDisplay? {
        let port = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleDPTXPort"))
        guard port != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(port) }
        return HDMIDisplay(hints: property("DisplayHints", on: port) as? [String: Any])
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
