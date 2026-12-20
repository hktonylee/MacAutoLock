import Testing
@testable import MacAutoLock

@Test func twoSeparateMenuBarClicksOpenSettingsOnce() {
    var clicks = StatusItemClicks()
    let opened = [1, 1.25, 1.375, 1.5].map { clicks.registerClick(at: $0, interval: 0.5) }
    #expect(opened == [false, true, false, true])
}

@Test func aSlowClickStartsANewPair() {
    var clicks = StatusItemClicks()
    let opened = [1, 1.5, 1.75].map { clicks.registerClick(at: $0, interval: 0.25) }
    #expect(opened == [false, false, true])
}
