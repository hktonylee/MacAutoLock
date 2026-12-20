import Foundation
import IOKit

final class USBMonitor {
    private let onChange: (LockTrigger) -> Void
    private var port: IONotificationPortRef?
    private var source: CFRunLoopSource?
    private var inserted: io_iterator_t = IO_OBJECT_NULL
    private var removed: io_iterator_t = IO_OBJECT_NULL

    init(onChange: @escaping (LockTrigger) -> Void) {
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
                if USBMonitor.drain(iterator), let context {
                    Unmanaged<USBMonitor>.fromOpaque(context).takeUnretainedValue().onChange(.usbInserted)
                }
            },
            context, &inserted
        )
        guard insertionResult == KERN_SUCCESS else { return false }
        // Draining arms the notification. Devices present at startup are the baseline.
        Self.drain(inserted)

        let removalResult = IOServiceAddMatchingNotification(
            port, kIOTerminatedNotification, IOServiceMatching("IOUSBHostDevice"),
            { context, iterator in
                if USBMonitor.drain(iterator), let context {
                    Unmanaged<USBMonitor>.fromOpaque(context).takeUnretainedValue().onChange(.usbRemoved)
                }
            },
            context, &removed
        )
        guard removalResult == KERN_SUCCESS else { return false }
        Self.drain(removed)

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

    @discardableResult
    private static func drain(_ iterator: io_iterator_t) -> Bool {
        var foundDevice = false
        while case let device = IOIteratorNext(iterator), device != IO_OBJECT_NULL {
            IOObjectRelease(device)
            foundDevice = true
        }
        return foundDevice
    }
}
