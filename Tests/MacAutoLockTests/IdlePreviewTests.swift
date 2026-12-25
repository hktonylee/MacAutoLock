import AppKit
import Testing
@testable import MacAutoLock

@MainActor
@Test func idlePreviewRunsOncePerIdlePeriodAndPersistsDelay() throws {
    _ = NSApplication.shared
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let preview = IdlePreview(defaults: defaults)
    let picker = preview.makePicker()
    #expect(picker.title == "Off")
    #expect(!preview.shouldStart(after: 3600))

    picker.selectItem(withTag: 2)
    picker.sendAction(picker.action, to: picker.target)
    let reopened = IdlePreview(defaults: defaults)
    #expect(reopened.makePicker().title == "2 min")
    #expect(!reopened.shouldStart(after: 119.9))
    #expect(reopened.shouldStart(after: 120))
    #expect(!reopened.shouldStart(after: 125))
    #expect(!reopened.shouldStart(after: 1))
    #expect(reopened.shouldStart(after: 125))

    picker.selectItem(withTag: 0)
    picker.sendAction(picker.action, to: picker.target)
    #expect(!preview.shouldStart(after: 3600))
}
