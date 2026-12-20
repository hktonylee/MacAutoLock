import AppKit
import Testing
@testable import MacAutoLock

@MainActor
@Test func addAndRemoveHDMIDevices() throws {
    _ = NSApplication.shared
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let id = UUID().uuidString
    var connections: Set<String> = []
    let monitor = DisplayMonitor(
        readConnections: { connections },
        readHDMI: { HDMIDisplay(hints: ["EDID UUID": id, "ProductName": "TV"]) },
        defaults: defaults
    ) { _ in }
    monitor.sample()
    let view = HDMIDevicesView(displays: monitor)
    #expect(view.table.numberOfRows == 0)
    #expect(!view.removeButton.isEnabled)
    #expect(view.pickerMenu().items.first?.action == nil)
    view.removeSelected()

    connections = ["HDMI"]
    monitor.sample()
    monitor.sample()
    let item = try #require(view.pickerMenu().items.first)
    #expect(item.title == "TV")
    #expect(item.action != nil)
    monitor.ignoredHDMI["other"] = "Monitor"
    view.addDevice(item)
    #expect(view.table.numberOfRows == 2)
    #expect(monitor.ignoredHDMI[id] == "TV")
    #expect(view.pickerMenu().items.first?.action == nil)
    let row = view.tableView(view.table, viewFor: nil, row: 1) as? NSTextField
    #expect(row?.stringValue == "TV")

    connections = []
    monitor.sample()
    monitor.sample()
    view.table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
    #expect(view.removeButton.isEnabled)
    view.removeButton.performClick(nil)
    #expect(!view.removeButton.isEnabled)
    #expect(view.table.numberOfRows == 1)
    view.addDevice(item)
    #expect(monitor.ignoredHDMI == ["other": "Monitor"])
}
