import Foundation
import IOKit

struct USBDevice {
    let id: String
    let name: String

    init?(vendor: Int?, product: Int?, serial: String?, location: UInt32?, name: String?) {
        guard let vendor, let product else { return nil }
        let model = String(format: "%04X:%04X", vendor, product)
        if let serial = serial?.trimmingCharacters(in: .whitespacesAndNewlines), !serial.isEmpty {
            id = "\(model):serial:\(serial)"
        } else if let location, location != 0 {
            id = "\(model):port:\(String(location, radix: 16))"
        } else {
            return nil
        }
        self.name = name ?? "USB device \(model)"
    }

    static func read(_ device: io_service_t) -> USBDevice? {
        func property(_ key: String) -> CFTypeRef? {
            IORegistryEntryCreateCFProperty(device, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        return USBDevice(
            vendor: property("idVendor") as? Int, product: property("idProduct") as? Int,
            serial: property("USB Serial Number") as? String, location: property("locationID") as? UInt32,
            name: property("USB Product Name") as? String
        )
    }
}

final class USBMonitor {
    private let defaults: UserDefaults
    private var connected: [UInt64: USBDevice] = [:]

    var connectedDevices: [String: String] {
        var names: [String: String] = [:]
        for device in connected.values { names[device.id] = device.name }
        return names
    }

    var ignoredDevices: [String: String] {
        get { defaults.dictionary(forKey: "ignoredUSB") as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: "ignoredUSB") }
    }

    private let onChange: (LockTrigger) -> Void
    private var port: IONotificationPortRef?
    private var source: CFRunLoopSource?
    private var inserted: io_iterator_t = IO_OBJECT_NULL
    private var removed: io_iterator_t = IO_OBJECT_NULL

    init(defaults: UserDefaults = .standard, onChange: @escaping (LockTrigger) -> Void) {
        self.defaults = defaults
        self.onChange = onChange
    }

    func start() -> Bool {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return false }
        self.port = port
        guard let source = IONotificationPortGetRunLoopSource(port)?.takeUnretainedValue() else { return false }
        self.source = source

        let context = Unmanaged.passUnretained(self).toOpaque()
        let insertionResult = IOServiceAddMatchingNotification(
            port, kIOFirstMatchNotification, IOServiceMatching("IOUSBHostDevice"),
            { context, iterator in
                guard let context else { return }
                let monitor = Unmanaged<USBMonitor>.fromOpaque(context).takeUnretainedValue()
                monitor.drain(iterator, .usbInserted, notify: true)
            },
            context, &inserted
        )
        guard insertionResult == KERN_SUCCESS else { return false }
        // Draining arms the notification. Devices present at startup are the baseline.
        drain(inserted, .usbInserted, notify: false)

        let removalResult = IOServiceAddMatchingNotification(
            port, kIOTerminatedNotification, IOServiceMatching("IOUSBHostDevice"),
            { context, iterator in
                guard let context else { return }
                let monitor = Unmanaged<USBMonitor>.fromOpaque(context).takeUnretainedValue()
                monitor.drain(iterator, .usbRemoved, notify: true)
            },
            context, &removed
        )
        guard removalResult == KERN_SUCCESS else { return false }
        drain(removed, .usbRemoved, notify: false)

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        return true
    }

    deinit {
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if inserted != IO_OBJECT_NULL { IOObjectRelease(inserted) }
        if removed != IO_OBJECT_NULL { IOObjectRelease(removed) }
        if let port { IONotificationPortDestroy(port) }
    }

    private func drain(_ iterator: io_iterator_t, _ event: LockTrigger, notify: Bool) {
        var changes: [(UInt64?, USBDevice?)] = []
        while case let service = IOIteratorNext(iterator), service != IO_OBJECT_NULL {
            defer { IOObjectRelease(service) }
            var id: UInt64 = 0
            let valid = IORegistryEntryGetRegistryEntryID(service, &id) == KERN_SUCCESS
            changes.append((valid ? id : nil, event == .usbInserted ? USBDevice.read(service) : nil))
        }
        process(changes, event, notify: notify)
    }

    func process(_ changes: [(UInt64?, USBDevice?)], _ event: LockTrigger, notify: Bool = true) {
        let ignored = ignoredDevices
        var shouldReport = false
        for (registryID, device) in changes {
            guard let registryID else {
                shouldReport = true
                continue
            }
            // Terminated services may no longer expose their USB properties.
            let identity: USBDevice?
            if event == .usbInserted {
                connected[registryID] = device
                identity = device
            } else {
                identity = connected.removeValue(forKey: registryID)
            }
            if identity.flatMap({ ignored[$0.id] }) == nil { shouldReport = true }
        }
        if notify && shouldReport { onChange(event) }
    }
}
