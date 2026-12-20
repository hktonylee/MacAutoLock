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
    let view = DevicesView(kind: "HDMI", monitor: monitor)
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

@MainActor
@Test func usbPickerDistinguishesDevicesAndRemovesOfflineEntries() throws {
    _ = NSApplication.shared
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let monitor = USBMonitor(defaults: defaults) { _ in }
    let view = DevicesView(kind: "USB", monitor: monitor)
    #expect(view.pickerMenu().items.first?.action == nil)
    let first = try #require(USBDevice(vendor: 1, product: 2, serial: nil, location: 1, name: "Hub"))
    let second = try #require(USBDevice(vendor: 1, product: 2, serial: nil, location: 2, name: "Hub"))
    monitor.process([(1, first), (2, second)], .usbInserted)
    let menu = view.pickerMenu()
    try #require(menu.items.count == 2)
    #expect(menu.items[0].title != menu.items[1].title)
    view.addDevice(menu.items[1])
    #expect(monitor.ignoredDevices == [second.id: "Hub"])
    #expect(view.pickerMenu().items[1].action == nil)
    view.addDevice(menu.items[0])
    #expect(view.table.numberOfRows == 2)
    monitor.process([(1, nil), (2, nil)], .usbRemoved)
    view.table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
    view.removeButton.performClick(nil)
    #expect(monitor.ignoredDevices == [second.id: "Hub"])
    #expect(!view.removeButton.isEnabled)
    #expect(defaults.object(forKey: "ignoredHDMI") == nil)
}
