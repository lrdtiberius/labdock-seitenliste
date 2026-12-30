import AppKit
import SwiftUI

@main
@MainActor
enum LabDockMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = LabDockDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
private final class LabDockDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let navigation = SettingsNavigation()
    private var store: DockStore?
    private var panels: DockPanelController?
    private var statusItem: NSStatusItem?
    private var toggleItem: NSMenuItem?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let catalog = AppCatalog(ownIdentifier: Bundle.main.bundleIdentifier ?? "de.lrdtiberius.labdock")
        let store = DockStore(catalog: catalog)
        store.reportError = { [weak self] in self?.showError(title: $0, details: $1) }
        self.store = store
        installKeyboardMenus()
        installStatusMenu()
        panels = DockPanelController(store: store) { [weak self] in self?.showSettings(tab: .shortcuts) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    func menuWillOpen(_ menu: NSMenu) {
        toggleItem?.state = store?.preferences.isEnabled == true ? .on : .off
    }

    private func installKeyboardMenus() {
        let main = NSMenu()
        let application = NSMenuItem()
        application.submenu = NSMenu(title: "LabDock")
        application.submenu?.addItem(withTitle: "Einstellungen …", action: #selector(openSettings), keyEquivalent: ",").target = self
        application.submenu?.addItem(withTitle: "LabDock beenden", action: #selector(quit), keyEquivalent: "q").target = self
        main.addItem(application)

        let file = NSMenuItem()
        file.submenu = NSMenu(title: "Ablage")
        file.submenu?.addItem(withTitle: "Schließen", action: #selector(closeSettings), keyEquivalent: "w").target = self
        main.addItem(file)

        let edit = NSMenuItem()
        edit.submenu = NSMenu(title: "Bearbeiten")
        edit.submenu?.addItem(withTitle: "Ausschneiden", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.submenu?.addItem(withTitle: "Kopieren", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.submenu?.addItem(withTitle: "Einsetzen", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.submenu?.addItem(withTitle: "Alles auswählen", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        main.addItem(edit)
        NSApp.mainMenu = main
    }

    private func installStatusMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let icon = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: "LabDock")
            icon?.isTemplate = true
            button.image = icon
            button.toolTip = "LabDock"
            button.setAccessibilityLabel("LabDock")
        }

        let menu = NSMenu()
        menu.delegate = self
        toggleItem = menu.addItem(withTitle: "Startleiste anzeigen", action: #selector(toggleDock), keyEquivalent: "")
        toggleItem?.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Programme hinzufügen …", action: #selector(openCatalog), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Webseite hinzufügen …", action: #selector(openWebsite), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Einstellungen …", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "LabDock beenden", action: #selector(quit), keyEquivalent: "q").target = self
        item.menu = menu
        statusItem = item
    }

    @objc private func toggleDock() { store?.preferences.isEnabled.toggle() }
    @objc private func openCatalog() { showSettings(tab: .shortcuts, picker: .programs) }
    @objc private func openWebsite() { showSettings(tab: .shortcuts, picker: .website) }
    @objc private func openSettings() { showSettings() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func closeSettings() {
        if navigation.picker != nil { navigation.picker = nil }
        else { settingsWindow?.performClose(nil) }
    }

    private func showSettings(tab: SettingsNavigation.Tab? = nil, picker: SettingsNavigation.Picker? = nil) {
        guard let store else { return }
        store.refreshCatalog()
        let window: NSWindow
        if let settingsWindow {
            window = settingsWindow
        } else {
            let view = SettingsView(store: store, navigation: navigation)
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 594, height: 540),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
            window.contentViewController = NSHostingController(rootView: view)
            window.title = "LabDock – Einstellungen"
            window.contentMinSize = NSSize(width: 570, height: 535)
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        if let tab { navigation.tab = tab }
        if let picker { navigation.picker = picker }
    }

    private func showError(title: String, details: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = details
        alert.addButton(withTitle: "OK")
        NSApp.activate()
        if let settingsWindow, settingsWindow.isVisible, settingsWindow.attachedSheet == nil {
            alert.beginSheetModal(for: settingsWindow)
        } else {
            alert.runModal()
        }
    }
}
