import Foundation

enum LockTrigger: String, CaseIterable {
    case displayAdded = "lockOnDisplayAdded"
    case displayRemoved = "lockOnDisplayRemoved"
    case usbInserted = "lockOnUSBInsertion"
    case usbRemoved = "lockOnUSBRemoval"

    var title: String {
        switch self {
        case .displayAdded: "Monitor added"
        case .displayRemoved: "Monitor removed"
        case .usbInserted: "USB device inserted"
        case .usbRemoved: "USB device removed"
        }
    }
}

struct LockTriggers {
    let defaults: UserDefaults
    let lock: () -> Void

    init(defaults: UserDefaults = .standard, lock: @escaping () -> Void) {
        self.defaults = defaults
        self.lock = lock
        let legacyDisplayDefault = defaults.object(forKey: "lockOnHDMIChange") as? Bool ?? true
        defaults.register(defaults: [
            LockTrigger.displayAdded.rawValue: legacyDisplayDefault,
            LockTrigger.displayRemoved.rawValue: legacyDisplayDefault,
            LockTrigger.usbInserted.rawValue: true,
            LockTrigger.usbRemoved.rawValue: true
        ])
    }

    subscript(trigger: LockTrigger) -> Bool {
        get { defaults.bool(forKey: trigger.rawValue) }
        nonmutating set { defaults.set(newValue, forKey: trigger.rawValue) }
    }

    func receive(_ trigger: LockTrigger) {
        if self[trigger] {
            lock()
        }
    }
}
