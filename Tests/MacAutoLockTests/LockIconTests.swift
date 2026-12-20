import AppKit
import Testing
@testable import MacAutoLock

@Test func menuBarLockHasTransparentA() throws {
    let icon = menuBarIcon()
    #expect(icon.isTemplate)
    #expect(icon.accessibilityDescription == "Auto Lock")
    let data = try #require(icon.tiffRepresentation)
    let bitmap = try #require(NSBitmapImageRep(data: data))
    #expect(bitmap.colorAt(x: 3, y: 12)?.alphaComponent == 1)
    #expect(bitmap.colorAt(x: 9, y: 13)?.alphaComponent == 0)
    #expect(bitmap.colorAt(x: 9, y: 15)?.alphaComponent == 1)
}
