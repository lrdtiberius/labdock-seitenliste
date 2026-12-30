import AppKit
import CoreGraphics

@MainActor
final class DockPanelController {
    private let store: DockStore
    private let showShortcuts: () -> Void
    private var rails: [String: DisplayRail] = [:]
    private var hoverTimer: Timer?

    init(store: DockStore, showShortcuts: @escaping () -> Void) {
        self.store = store
        self.showShortcuts = showShortcuts
        store.dockDidChange = { [weak self] in self?.update() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(screenConfigurationChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            self, selector: #selector(screenConfigurationChanged), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil
        )
        workspace.addObserver(
            self, selector: #selector(screenConfigurationChanged), name: NSWorkspace.didWakeNotification, object: nil
        )
        update()
    }

    @objc private func screenConfigurationChanged() { update(reorder: true) }

    private func update(reorder: Bool = false) {
        let screens = NSScreen.screens.map(Display.init)
        store.updateDisplays(screens.map { DisplayChoice(id: $0.id, name: $0.screen.localizedName) })
        let preferences = store.preferences
        let selected: [Display]
        if !preferences.isEnabled {
            selected = []
        } else if preferences.display == DockPreferences.allDisplays {
            selected = screens
        } else {
            let preferred = screens.first { $0.id == preferences.display } ?? screens.first
            selected = preferred.map { [$0] } ?? []
        }
        let active = Set(selected.map(\.id))
        for id in Array(rails.keys) where !active.contains(id) {
            rails.removeValue(forKey: id)?.close()
        }
        for display in selected {
            let rail = rails[display.id] ?? DisplayRail(store: store, showShortcuts: showShortcuts)
            rails[display.id] = rail
            let layout = DockLayout(
                screen: display.screen.frame, visible: display.screen.visibleFrame,
                neighbors: screens.filter { $0.id != display.id }.map { $0.screen.frame },
                preferences: preferences, count: store.pins.count
            )
            rail.update(layout: layout, preferences: preferences, reorder: reorder)
        }
        monitorHover(preferences.autoHide && !rails.isEmpty)
    }

    private func monitorHover(_ enabled: Bool) {
        if enabled, hoverTimer == nil {
            let timer = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkHover() }
            }
            timer.tolerance = 0.01
            RunLoop.main.add(timer, forMode: .common)
            hoverTimer = timer
        } else if !enabled {
            hoverTimer?.invalidate()
            hoverTimer = nil
        }
    }

    private func checkHover() {
        let pointer = NSEvent.mouseLocation
        let time = ProcessInfo.processInfo.systemUptime
        for rail in rails.values { rail.checkHover(at: pointer, time: time) }
    }
}

private struct Display {
    let screen: NSScreen
    let id: String

    init(_ screen: NSScreen) {
        self.screen = screen
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        let number = (screen.deviceDescription[key] as? NSNumber)?.uint32Value ?? 0
        let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
        id = uuid.map { CFUUIDCreateString(nil, $0) as String } ?? "display-\(number)"
    }
}

@MainActor
private final class DisplayRail {
    private let panel = RailPanel()
    private let handle = RailPanel()
    private let strip: DockStrip
    private var layout: DockLayout?
    private var reveal = DockRevealState()
    private var autoHide = false

    init(store: DockStore, showShortcuts: @escaping () -> Void) {
        strip = DockStrip(store: store, showShortcuts: showShortcuts)
        panel.title = "LabDock Startleiste"
        panel.hasShadow = true
        panel.contentView = strip
        handle.title = "LabDock Einblendmarkierung"
        handle.ignoresMouseEvents = true
        handle.hasShadow = false
        handle.contentView = RevealHandle(frame: .zero)
    }

    func update(layout: DockLayout, preferences: DockPreferences, reorder: Bool) {
        self.layout = layout
        strip.update()
        if panel.frame != layout.panel { panel.setFrame(layout.panel, display: true) }
        if handle.frame != layout.handle { handle.setFrame(layout.handle, display: true) }

        var behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .transient, .ignoresCycle]
        if preferences.showInFullScreen { behavior.insert(.fullScreenAuxiliary) }
        else { behavior.insert(.fullScreenNone) }
        let changedBehavior = panel.collectionBehavior != behavior
        if changedBehavior {
            panel.collectionBehavior = behavior
            handle.collectionBehavior = behavior
        }
        if autoHide != preferences.autoHide {
            autoHide = preferences.autoHide
            reveal = DockRevealState()
        }
        updateVisibility(reorder: reorder || changedBehavior)
    }

    func checkHover(at point: CGPoint, time: TimeInterval) {
        guard autoHide, let layout else { return }
        let wasVisible = reveal.isVisible
        let nearHandle = layout.activationZone.contains(point)
        reveal.update(at: time, nearHandle: nearHandle,
                      nearPanel: nearHandle || layout.holdZone.contains(point), interacting: strip.isInteracting)
        if wasVisible != reveal.isVisible { updateVisibility() }
    }

    func close() {
        panel.close()
        handle.close()
    }

    private func updateVisibility(reorder: Bool = false) {
        let visible = !autoHide || reveal.isVisible
        let show = visible ? panel : handle
        let hide = visible ? handle : panel
        if hide.isVisible { hide.orderOut(nil) }
        if reorder || !show.isVisible { show.orderFrontRegardless() }
    }
}

private final class RailPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        isMovable = false
        hidesOnDeactivate = false
        allowsToolTipsWhenApplicationIsInactive = true
        animationBehavior = .none
        level = .floating
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class RevealHandle: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.withAlphaComponent(0.86).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 2.5, yRadius: 2.5).fill()
        NSColor.labelColor.withAlphaComponent(0.45).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 2), xRadius: 1.5, yRadius: 1.5).fill()
    }
}
