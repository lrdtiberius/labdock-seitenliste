import AppKit

private extension NSPasteboard.PasteboardType {
    static let dockItem = Self("de.lrdtiberius.labdock.pin")
}

@MainActor
final class DockStrip: NSView {
    private enum Drop {
        case move(String)
        case add([DockImport])
    }

    private let store: DockStore
    private let backdrop = NSVisualEffectView()
    private let scroll = NSScrollView()
    private let document = DockDocumentView()
    private let addButton = DockAddButton()
    private let divider = NSBox()
    private var buttons: [String: DockShortcutButton] = [:]
    private var order: [String] = []
    private var dimensions = DockPreferences().dimensions
    private var drop: Drop?
    private var dragging = false
    private var trackingMenu = false
    private let showShortcuts: () -> Void

    var isInteracting: Bool { dragging || trackingMenu || drop != nil }
    override var isFlipped: Bool { true }

    init(store: DockStore, showShortcuts: @escaping () -> Void) {
        self.store = store
        self.showShortcuts = showShortcuts
        super.init(frame: .zero)

        wantsLayer = true
        layer?.cornerRadius = 19
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        updateBorder()

        backdrop.material = .popover
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        addSubview(backdrop)

        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.scrollerStyle = .legacy
        scroll.autohidesScrollers = false
        scroll.horizontalScrollElasticity = .none
        scroll.verticalScrollElasticity = .none
        scroll.documentView = document
        addSubview(scroll)

        divider.boxType = .separator
        addSubview(divider)

        addButton.isBordered = false
        addButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)
        addButton.imagePosition = .imageOnly
        addButton.toolTip = "Verknüpfungen hinzufügen"
        addButton.setAccessibilityLabel("Verknüpfungen hinzufügen")
        addButton.setAccessibilityIdentifier("dock.add")
        addButton.target = self
        addButton.action = #selector(addShortcut)
        addSubview(addButton)

        registerForDraggedTypes([.dockItem, .fileURL, .URL])
    }

    required init?(coder: NSCoder) { nil }

    func update() {
        let preferences = store.preferences
        let previousDimensions = dimensions
        dimensions = preferences.dimensions
        backdrop.alphaValue = preferences.opacity

        let pins = store.pins
        let newOrder = pins.map(\.id)
        let active = Set(newOrder)
        for id in Array(buttons.keys) where !active.contains(id) {
            buttons.removeValue(forKey: id)
        }
        for pin in pins {
            let button: DockShortcutButton
            if let existing = buttons[pin.id] {
                button = existing
            } else {
                button = DockShortcutButton(id: pin.id, isWebsite: pin.application == nil)
                button.open = { [weak self] in self?.store.open(pin.id) }
                button.contextMenu = { [weak self] in self?.menu(for: pin.id) }
                button.onInteraction = { [weak self] in self?.dragging = $0 }
                buttons[pin.id] = button
            }
            button.update(
                name: pin.name, icon: store.icon(for: pin), size: dimensions.iconSize,
                running: store.runningIDs.contains(pin.id), missing: store.unavailableIDs.contains(pin.id)
            )
        }
        let changedOrder = order != newOrder
        if changedOrder { document.subviews = newOrder.compactMap { buttons[$0] } }
        let needsLayout = changedOrder
            || dimensions.iconSize != previousDimensions.iconSize || dimensions.spacing != previousDimensions.spacing
        order = newOrder
        if needsLayout { self.needsLayout = true }
    }

    override func layout() {
        super.layout()
        backdrop.frame = bounds
        let padding = DockDimensions.padding
        let bottom = bounds.height - padding
        let footerY = bottom - DockDimensions.footerHeight
        addButton.frame = NSRect(x: padding, y: footerY, width: bounds.width - 2 * padding,
                                 height: DockDimensions.footerHeight)
        let hasApps = !order.isEmpty
        divider.isHidden = !hasApps
        scroll.isHidden = !hasApps
        guard hasApps else { return }

        let scrollHeight = max(0, footerY - DockDimensions.footerGap - padding)
        let appsHeight = dimensions.appsHeight(order.count)
        divider.frame = NSRect(x: padding + 6, y: footerY - 5, width: bounds.width - 2 * (padding + 6), height: 1)
        scroll.frame = NSRect(x: 0, y: padding, width: bounds.width, height: scrollHeight)
        let needsScrollbar = appsHeight > scrollHeight
        if scroll.hasVerticalScroller != needsScrollbar {
            scroll.hasVerticalScroller = needsScrollbar
            if needsScrollbar {
                scroll.verticalScroller?.controlSize = .small
                scroll.tile()
            }
        }
        document.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: max(appsHeight, scrollHeight))
        for (index, id) in order.enumerated() {
            buttons[id]?.frame = NSRect(
                x: 5, y: CGFloat(index) * dimensions.rowStride,
                width: document.bounds.width - 10, height: dimensions.rowHeight
            )
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        clearDrop()
        let pasteboard = sender.draggingPasteboard
        if sender.draggingSource is DockShortcutButton,
           let id = pasteboard.string(forType: .dockItem), order.contains(id) {
            drop = .move(id)
        } else {
            let items = store.dropItems(from: pasteboard)
            if !items.isEmpty { drop = .add(items) }
        }
        return draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard let drop else { return [] }
        scrollDuringDrop(to: convert(sender.draggingLocation, from: nil))
        let index = insertionIndex(for: sender)
        let boundary = CGFloat(index) * dimensions.rowStride - dimensions.spacing / 2
        document.mark = min(max(boundary, 2), max(2, document.bounds.height - 2))
        switch drop {
        case .move: return .move
        case .add: return .copy
        }
    }

    override func wantsPeriodicDraggingUpdates() -> Bool { true }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        clearDrop()
    }

    override func draggingEnded(_ sender: any NSDraggingInfo) {
        clearDrop()
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let index = insertionIndex(for: sender)
        defer { clearDrop() }
        switch drop {
        case let .move(id): return store.move(id, to: index)
        case let .add(items): return store.addImports(items, at: index)
        case nil: return false
        }
    }

    @objc private func addShortcut() {
        showShortcuts()
    }

    @objc private func launchFromMenu(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { store.open(id) }
    }

    @objc private func removeFromMenu(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { store.remove(id) }
    }

    @objc private func moveFromMenu(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { store.move(id, to: sender.tag) }
    }

    private func insertionIndex(for info: any NSDraggingInfo) -> Int {
        let local = document.convert(info.draggingLocation, from: nil)
        return dimensions.insertionIndex(at: local.y, count: order.count)
    }

    private func scrollDuringDrop(to point: CGPoint) {
        guard scroll.hasVerticalScroller, scroll.frame.contains(point) else { return }
        let clip = scroll.contentView
        let maxOffset = max(0, document.bounds.height - clip.bounds.height)
        let step: CGFloat = 9
        if point.y < scroll.frame.minY + 19 {
            clip.scroll(to: NSPoint(x: 0, y: max(0, clip.bounds.minY - step)))
        } else if point.y > scroll.frame.maxY - 19 {
            clip.scroll(to: NSPoint(x: 0, y: min(maxOffset, clip.bounds.minY + step)))
        }
        scroll.reflectScrolledClipView(clip)
    }

    private func clearDrop() {
        drop = nil
        document.mark = nil
    }

    private func updateBorder() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.55).cgColor
        }
    }

    private func menu(for id: String) -> NSMenu? {
        guard let index = order.firstIndex(of: id),
              let item = store.pins.first(where: { $0.id == id }) else { return nil }
        let menu = NSMenu()
        menu.delegate = self
        func add(_ title: String, _ action: Selector, tag: Int = 0) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = id
            item.tag = tag
        }
        let openTitle: String
        switch item {
        case .website: openTitle = "Im Browser öffnen"
        case .application: openTitle = store.runningIDs.contains(id) ? "In den Vordergrund holen" : "Öffnen"
        }
        add(openTitle, #selector(launchFromMenu))
        if index > 0 { add("Nach oben bewegen", #selector(moveFromMenu), tag: index - 1) }
        if index < order.count - 1 { add("Nach unten bewegen", #selector(moveFromMenu), tag: index + 2) }
        menu.addItem(.separator())
        add("Aus LabDock entfernen", #selector(removeFromMenu))
        return menu
    }
}

extension DockStrip: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) { trackingMenu = true }
    func menuDidClose(_ menu: NSMenu) { trackingMenu = false }
}

private final class DockDocumentView: NSView {
    var mark: CGFloat? {
        didSet { if oldValue != mark { needsDisplay = true } }
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let mark else { return }
        NSColor.controlAccentColor.setFill()
        let line = NSRect(x: 12, y: mark - 1.5, width: bounds.width - 24, height: 3)
        NSBezierPath(roundedRect: line, xRadius: 1.5, yRadius: 1.5).fill()
    }
}

private final class DockAddButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
private final class DockShortcutButton: NSButton, NSDraggingSource {
    private let id: String
    private let isWebsite: Bool
    private var icon: NSImage?
    private var iconSize: CGFloat = 0
    private var running = false
    private var missing = false
    private var hover = false
    private var mouseDownPoint: NSPoint?
    private var tracker: NSTrackingArea?

    var open: (() -> Void)?
    var contextMenu: (() -> NSMenu?)?
    var onInteraction: ((Bool) -> Void)?

    init(id: String, isWebsite: Bool) {
        self.id = id
        self.isWebsite = isWebsite
        super.init(frame: .zero)
        isBordered = false
        target = self
        action = #selector(activatePin)
        setAccessibilityIdentifier(isWebsite ? "dock.website.\(id)" : "dock.app.\(id)")
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func update(name: String, icon: NSImage, size: CGFloat, running: Bool, missing: Bool) {
        guard title != name || self.icon !== icon || iconSize != size
                || self.running != running || self.missing != missing else { return }
        title = name
        self.icon = icon
        iconSize = size
        self.running = running
        self.missing = missing
        let status = isWebsite ? "Webseite im Browser öffnen" : (missing ? "Programm fehlt" : (running ? "Geöffnet" : ""))
        toolTip = status.isEmpty ? name : "\(name) · \(status)"
        setAccessibilityLabel(name)
        setAccessibilityHelp(status.isEmpty ? nil : status)
        needsDisplay = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracker { removeTrackingArea(tracker) }
        let tracker = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                     owner: self, userInfo: nil)
        addTrackingArea(tracker)
        self.tracker = tracker
    }

    override func mouseEntered(with event: NSEvent) {
        hover = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hover = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = event.locationInWindow
        onInteraction?(true)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard mouseDownPoint != nil else { return }
        mouseDownPoint = nil
        onInteraction?(false)
        needsDisplay = true
        if bounds.contains(convert(event.locationInWindow, from: nil)) { activatePin() }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let initial = mouseDownPoint, let icon else { return }
        let location = event.locationInWindow
        guard hypot(location.x - initial.x, location.y - initial.y) > 4 else { return }
        mouseDownPoint = nil
        needsDisplay = true
        let pasteboard = NSPasteboardItem()
        pasteboard.setString(id, forType: .dockItem)
        let item = NSDraggingItem(pasteboardWriter: pasteboard)
        item.setDraggingFrame(iconRect, contents: icon)
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        contextMenu?()
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? .move : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onInteraction?(false)
    }

    override func draw(_ dirtyRect: NSRect) {
        if hover || mouseDownPoint != nil {
            let fill = NSColor.labelColor.withAlphaComponent(mouseDownPoint != nil ? 0.18 : 0.09)
            fill.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 1), xRadius: 12, yRadius: 12).fill()
        }
        icon?.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: missing ? 0.5 : 1,
                   respectFlipped: true, hints: nil)
        if running {
            NSColor.labelColor.withAlphaComponent(0.76).setFill()
            NSBezierPath(ovalIn: NSRect(x: 3, y: (bounds.midY - 2.5).rounded(), width: 5, height: 5)).fill()
        }
    }

    @objc private func activatePin() { open?() }

    private var iconRect: NSRect {
        NSRect(x: ((bounds.width - iconSize) / 2 + 1).rounded(),
               y: ((bounds.height - iconSize) / 2).rounded(), width: iconSize, height: iconSize)
    }
}
