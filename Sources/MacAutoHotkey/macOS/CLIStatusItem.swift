import AppKit

/// Menu-bar presence for CLI-launched scripts: an "AHK" status item with the
/// script name, Stop Script, and Quit items — so any macahk run is killable
/// without hunting for the process in Activity Monitor.
///
/// Must inherit from NSObject: the menu items dispatch their actions through
/// the ObjC runtime, and a plain Swift class as target makes AppKit's
/// autoenable validation fail (every item renders greyed out).
final class CLIStatusItem: NSObject {
    private let title: String
    private let stopHandler: () -> Void

    init(title: String, stopHandler: @escaping () -> Void) {
        self.title = title
        self.stopHandler = stopHandler
    }

    /// Must be called on the main thread before the run loop is entered.
    func install() {
        NSApplication.shared.setActivationPolicy(.accessory)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "AHK"

        let menu = NSMenu()

        let scriptItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        scriptItem.isEnabled = false
        menu.addItem(scriptItem)
        menu.addItem(.separator())

        let stopItem = NSMenuItem(title: "Stop Script (Ctrl+Q)", action: #selector(stopScript), keyEquivalent: "")
        stopItem.target = self
        menu.addItem(stopItem)

        let quitItem = NSMenuItem(title: "Quit macahk", action: #selector(quit), keyEquivalent: "")
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
    }

    @objc private func stopScript() {
        stopHandler()
    }

    @objc private func quit() {
        stopHandler()
    }
}
