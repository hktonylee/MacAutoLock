import AppKit
import Testing
@testable import MacAutoLock

@MainActor
@Test(arguments: ["idlePreviewMinutes", "idleDisplaySleepMinutes"])
func idleActionRunsOncePerIdlePeriodAndPersistsDelay(key: String) throws {
    _ = NSApplication.shared
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let action = IdleAction(key, executable: "/usr/bin/true", arguments: [], defaults: defaults)
    let picker = action.makePicker()
    #expect(picker.itemArray.map(\.tag) == [0, 1, 2, 5, 10, 15, 30])
    #expect(picker.title == "Off")
    #expect(!action.shouldStart(after: 3600))

    picker.selectItem(withTag: 2)
    picker.sendAction(picker.action, to: picker.target)
    let reopened = IdleAction(key, executable: "/usr/bin/true", arguments: [], defaults: defaults)
    #expect(reopened.makePicker().title == "2 min")
    #expect(!reopened.shouldStart(after: 119.9))
    #expect(reopened.shouldStart(after: 120))
    #expect(!reopened.shouldStart(after: 125))
    #expect(!reopened.shouldStart(after: 1))
    #expect(reopened.shouldStart(after: 125))

    #expect(action.shouldStart(after: 120))
    picker.selectItem(withTag: 1)
    picker.sendAction(picker.action, to: picker.target)
    #expect(action.shouldStart(after: 120))

    picker.selectItem(withTag: 0)
    picker.sendAction(picker.action, to: picker.target)
    #expect(!action.shouldStart(after: 3600))
}

@MainActor
@Test func idleActionsKeepSeparateSettings() throws {
    _ = NSApplication.shared
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let preview = IdleAction("idlePreviewMinutes", executable: "/usr/bin/true", arguments: [], defaults: defaults)
    let sleep = IdleAction("idleDisplaySleepMinutes", executable: "/usr/bin/true", arguments: [], defaults: defaults)
    let previewPicker = preview.makePicker()
    let sleepPicker = sleep.makePicker()

    previewPicker.selectItem(withTag: 1)
    previewPicker.sendAction(previewPicker.action, to: previewPicker.target)
    sleepPicker.selectItem(withTag: 2)
    sleepPicker.sendAction(sleepPicker.action, to: sleepPicker.target)

    #expect(preview.shouldStart(after: 60))
    #expect(!sleep.shouldStart(after: 60))
    #expect(sleep.shouldStart(after: 120))
}
