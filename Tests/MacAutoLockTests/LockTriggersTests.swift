import Foundation
import Testing
@testable import MacAutoLock

@Test func allTriggersDefaultToEnabled() throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    var locks = 0
    let triggers = LockTriggers(defaults: defaults) { locks += 1 }

    for trigger in LockTrigger.allCases {
        #expect(triggers[trigger])
        triggers.receive(trigger)
    }
    #expect(locks == 4)
}

@Test(arguments: LockTrigger.allCases)
func eachTriggerCanBeDisabledIndependentlyAndPersists(disabled: LockTrigger) throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    var locks = 0
    let triggers = LockTriggers(defaults: defaults) { locks += 1 }

    for trigger in LockTrigger.allCases {
        triggers[trigger] = trigger != disabled
    }

    let reopened = LockTriggers(defaults: try #require(UserDefaults(suiteName: suite))) { locks += 1 }
    reopened.receive(disabled)
    #expect(locks == 0)
    for trigger in LockTrigger.allCases where trigger != disabled {
        reopened.receive(trigger)
    }
    #expect(locks == 3)
}

@Test(arguments: [true, false])
func oldHDMISettingCarriesOverToBothMonitorTriggers(legacyEnabled: Bool) throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(legacyEnabled, forKey: "lockOnHDMIChange")

    let triggers = LockTriggers(defaults: defaults) {}
    #expect(triggers[.displayAdded] == legacyEnabled)
    #expect(triggers[.displayRemoved] == legacyEnabled)

    triggers[.displayAdded] = !legacyEnabled
    let reopened = LockTriggers(defaults: defaults) {}
    #expect(reopened[.displayAdded] == !legacyEnabled)
    #expect(reopened[.displayRemoved] == legacyEnabled)
}
