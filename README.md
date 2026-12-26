# Auto Lock

Auto Lock is a macOS menu bar app for Apple Silicon Mac mini. It locks the signed-in session when a monitor is connected or disconnected over HDMI or USB-C (including Thunderbolt), or when macOS detects a USB device being added or removed.

<img src="docs/settings.png" width="390" alt="Auto Lock Settings with monitor, USB device, and Open at Login options">

## Build and run

Requires macOS 13 or newer, Xcode Command Line Tools, [mise](https://mise.jdx.dev/), and an **Apple Development** signing identity in your keychain.

```sh
mise install ruby@4
make app
open 'dist/macos/Auto Lock.app'
```

The [Makefile](Makefile) uses Bundler to install missing gems. [Fastlane](fastlane/Fastfile) builds the release executable, bundles the app, signs it, and verifies the signature.

For regular use, move the app to Applications before opening it. Double-click the padlock icon in the menu bar to open settings. If Auto Lock needs permission to send the macOS Lock Screen shortcut (Control–Command–Q), the warning shows where to add **Auto Lock.app** in **Privacy & Security**. Enable **Open at Login** to start monitoring each time you sign in.

Choose **Screen saver preview after idle** to start a full-screen preview after 1, 2, 5, 10, 15, or 30 minutes without input. Default is **Off**. Auto Lock checks every five seconds and starts the preview once per idle period. Preview does not request a lock or change macOS lock settings.

Choose **Display sleep after idle** to put your displays to sleep after the same choice of delays. This setting is also **Off** by default and runs once per idle period. To preview the screen saver before the displays sleep, set a shorter preview delay. If both actions are due on the same check, display sleep takes priority.

Monitor added, Monitor removed, USB device inserted, and USB device removed can each be enabled independently. All four are enabled by default. If you used an earlier version, your HDMI preference applies to both monitor triggers until you change them. Right-click the padlock for Settings or Quit.

Under **HDMI Devices**, click **+** and choose the connected display to skip both monitor triggers for it. The **Ignored devices** list persists across restarts. Select a row and click **−** to remove it, even while disconnected. Displays reporting the same EDID UUID share one setting. When the list has entries, Auto Lock waits up to two seconds for identification before applying normal triggers to an unknown display. USB-C and USB events remain independent.

Under **USB Devices**, click **+** to ignore a connected device for both insertion and removal. Select it and click **−** to restore locking, even while disconnected. The list persists across restarts. Auto Lock matches vendor and product IDs plus the serial number when available. Without a serial number, the setting applies to that model on that USB port. Hubs and their attached devices have separate entries.

Monitor triggers use the physical video connection state. Resolution, refresh rate, arrangement, and virtual display changes do not trigger a lock. Brief hot-plug pulses between stable connections are ignored. A monitor with a built-in USB hub can also generate independent USB device events.

Run the tests with Swift 6 or newer using `swift test --disable-xctest`.
