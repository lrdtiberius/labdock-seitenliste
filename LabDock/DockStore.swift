import AppKit
import Combine
import UniformTypeIdentifiers

struct DisplayChoice: Equatable, Identifiable {
    let id: String
    let name: String
}

struct DockImport {
    let item: DockItem
    let iconSource: URL?
}

@MainActor
final class DockStore: ObservableObject {
    @Published private(set) var pins: [DockItem] = []
    @Published private(set) var installed: [AppReference] = []
    @Published private(set) var runningIDs: Set<String> = []
    @Published private(set) var unavailableIDs: Set<String> = []
    @Published private(set) var displays: [DisplayChoice] = []
    @Published var preferences: DockPreferences {
        didSet {
            guard preferences != oldValue else { return }
            defaults.set(try? PropertyListEncoder().encode(preferences), forKey: Self.preferencesKey)
            dockDidChange?()
        }
    }

    var dockDidChange: (() -> Void)?
    var reportError: ((String, String) -> Void)?

    private static let pinsKey = "pinnedItems"
    private static let legacyPinsKey = "pinnedApplications"
    private static let preferencesKey = "dockPreferences"
    private let defaults: UserDefaults
    private let catalog: AppCatalog
    private let workspace: NSWorkspace
    private let websiteIconFolder: URL
    private var runningObservation: NSKeyValueObservation?
    private var icons: [String: NSImage] = [:]
    private var opening = Set<String>()

    init(defaults: UserDefaults = .standard, catalog: AppCatalog, workspace: NSWorkspace = .shared,
         websiteIconFolder: URL = .applicationSupportDirectory.appending(path: "LabDock/Website Icons")) {
        self.defaults = defaults
        self.catalog = catalog
        self.workspace = workspace
        self.websiteIconFolder = websiteIconFolder
        var loaded = defaults.data(forKey: Self.preferencesKey)
            .flatMap { try? PropertyListDecoder().decode(DockPreferences.self, from: $0) } ?? DockPreferences()
        loaded.clampDimensions()
        preferences = loaded

        installed = catalog.installed()
        if let data = defaults.data(forKey: Self.pinsKey) {
            pins = (try? PropertyListDecoder().decode([DockItem].self, from: data)) ?? []
        } else if let data = defaults.data(forKey: Self.legacyPinsKey) {
            let apps = (try? PropertyListDecoder().decode([AppReference].self, from: data)) ?? []
            setPins(apps.map(DockItem.application), forceSave: true)
        } else {
            setPins(installed.filter(\.isLabApp).map(DockItem.application), forceSave: true)
        }
        reconcilePins()
        updateRunning()
        runningObservation = workspace.observe(\.runningApplications, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.updateRunning() }
        }
    }

    func refreshCatalog() {
        installed = catalog.installed()
        icons.removeAll()
        reconcilePins()
    }

    func updateDisplays(_ screens: [DisplayChoice]) {
        if displays != screens { displays = screens }
    }

    func icon(for app: AppReference) -> NSImage {
        if unavailableIDs.contains(app.id) {
            return workspace.icon(for: .applicationBundle)
        }
        if let cached = icons[app.path] { return cached }
        let image = workspace.icon(forFile: app.path)
        icons[app.path] = image
        return image
    }

    func icon(for item: DockItem) -> NSImage {
        switch item {
        case .application(let app):
            return icon(for: app)
        case .website(let site):
            if let cached = icons[item.id] { return cached }
            let image = NSImage(contentsOf: iconFile(for: site)) ?? Self.websiteIcon(site)
            icons[item.id] = image
            return image
        }
    }

    func importItem(at file: URL) -> DockImport? {
        if file.pathExtension.lowercased() == "webloc" {
            return WebsiteShortcut(file: file).map { DockImport(item: .website($0), iconSource: file) }
        }
        return catalog.record(at: file).map { DockImport(item: .application($0), iconSource: nil) }
    }

    func dropItems(from pasteboard: NSPasteboard) -> [DockImport] {
        let files = pasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]
        ) as? [URL] ?? []
        let nameType = NSPasteboard.PasteboardType("public.url-name")
        let sites = (pasteboard.pasteboardItems ?? []).compactMap { entry -> DockImport? in
            guard let url = entry.string(forType: .URL),
                  let site = WebsiteShortcut(url, name: entry.string(forType: nameType)) else { return nil }
            return DockImport(item: .website(site), iconSource: nil)
        }
        var known = Set(pins.map(\.destination))
        return (files.compactMap(importItem(at:)) + sites).filter { entry in
            known.insert(entry.item.destination).inserted || entry.iconSource != nil
        }
    }

    @discardableResult
    func add(_ urls: [URL], at index: Int) -> Bool {
        addImports(urls.compactMap(importItem(at:)), at: index)
    }

    @discardableResult
    func addImports(_ imports: [DockImport], at index: Int) -> Bool {
        let newPins = DockOrder.inserting(imports.map(\.item), at: index, into: pins)
        var changedIcon = false
        var copied = Set<DockItem.Destination>()
        for entry in imports {
            let destination = entry.item.destination
            guard let file = entry.iconSource, copied.insert(destination).inserted,
                  let pin = newPins.first(where: { $0.destination == destination }),
                  case .website(let site) = pin else { continue }
            if saveIcon(from: file, for: site) {
                icons.removeValue(forKey: pin.id)
                changedIcon = true
            }
        }
        if setPins(newPins) { return true }
        if changedIcon {
            objectWillChange.send()
            dockDidChange?()
        }
        return changedIcon
    }

    @discardableResult
    func add(_ items: [DockItem], at index: Int) -> Bool {
        setPins(DockOrder.inserting(items, at: index, into: pins))
    }

    @discardableResult
    func move(_ id: String, to index: Int) -> Bool {
        setPins(DockOrder.moving(id, to: index, in: pins))
    }

    func remove(_ id: String) {
        let item = pins.first { $0.id == id }
        unavailableIDs.remove(id)
        icons.removeValue(forKey: id)
        if setPins(pins.filter { $0.id != id }), case .website(let site)? = item {
            try? FileManager.default.removeItem(at: iconFile(for: site))
        }
    }

    func open(_ id: String) {
        guard let item = pins.first(where: { $0.id == id }) else { return }
        switch item {
        case .application(let app):
            openApplication(app)
        case .website(let site):
            if let address = WebsiteShortcut.webAddress(site.address.absoluteString), workspace.open(address) { return }
            reportError?("„\(site.name)“ konnte nicht geöffnet werden.", "Prüfe die Webadresse und den Standardbrowser in macOS.")
        }
    }

    private func openApplication(_ app: AppReference) {
        let id = app.id
        guard !opening.contains(id) else { return }
        var resolved = resolve(app)
        if resolved == nil {
            refreshCatalog()
            resolved = resolve(app)
        }
        guard let current = resolved else {
            if let running = workspace.runningApplications.first(where: {
                $0.bundleIdentifier?.lowercased() == id && !$0.isTerminated
            }), focus(running) { return }
            reportError?("„\(app.name)“ wurde nicht gefunden.",
                         "Sobald das Programm wieder installiert ist, verwendet LabDock dieselbe Verknüpfung.")
            return
        }

        if unavailableIDs.remove(id) != nil { dockDidChange?() }
        setPins(pins.map { $0.id == id ? .application(current) : $0 })
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.allowsRunningApplicationSubstitution = true
        configuration.createsNewApplicationInstance = false
        opening.insert(id)
        workspace.openApplication(at: current.url, configuration: configuration) { [weak self] running, error in
            Task { @MainActor in
                guard let self else { return }
                self.opening.remove(id)
                self.updateRunning()
                if let error {
                    self.reportError?("„\(current.name)“ konnte nicht geöffnet werden.", error.localizedDescription)
                } else if let running, running.isHidden || !running.isActive {
                    _ = self.focus(running)
                }
            }
        }
    }

    private func focus(_ app: NSRunningApplication) -> Bool {
        if app.isHidden { app.unhide() }
        if NSApp.isActive {
            NSApp.yieldActivation(to: app)
            return app.activate(from: .current, options: [])
        }
        return app.activate(options: [])
    }

    private func resolve(_ app: AppReference) -> AppReference? {
        catalog.resolve(app, installed: installed) {
            workspace.urlForApplication(withBundleIdentifier: app.bundleIdentifier)
        }
    }

    private func reconcilePins() {
        var missing = Set<String>()
        let refreshed = pins.map { item -> DockItem in
            guard let app = item.application else { return item }
            if let current = resolve(app) { return .application(current) }
            missing.insert(app.id)
            return item
        }
        if unavailableIDs != missing { unavailableIDs = missing }
        if !setPins(refreshed) { dockDidChange?() }
    }

    @discardableResult
    private func setPins(_ newPins: [DockItem], forceSave: Bool = false) -> Bool {
        let changed = newPins != pins
        guard changed || forceSave, let data = try? PropertyListEncoder().encode(newPins) else { return false }
        pins = newPins
        defaults.set(data, forKey: Self.pinsKey)
        if changed { dockDidChange?() }
        return changed
    }

    private func updateRunning() {
        let ids = Set(workspace.runningApplications.compactMap { app in
            app.isTerminated ? nil : app.bundleIdentifier?.lowercased()
        })
        guard ids != runningIDs else { return }
        let visibleChange = pins.contains { ids.contains($0.id) != runningIDs.contains($0.id) }
        runningIDs = ids
        if visibleChange { dockDidChange?() }
    }

    private func iconFile(for site: WebsiteShortcut) -> URL {
        websiteIconFolder.appendingPathComponent(site.id.uuidString).appendingPathExtension("png")
    }

    private func saveIcon(from source: URL, for site: WebsiteShortcut) -> Bool {
        let pixels = 192
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return false }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        let frame = NSRect(x: 0, y: 0, width: pixels, height: pixels)
        context.cgContext.clear(frame)
        workspace.icon(forFile: source.path).draw(in: frame)
        NSGraphicsContext.restoreGraphicsState()

        let target = iconFile(for: site)
        guard let data = bitmap.representation(using: .png, properties: [:]),
              (try? Data(contentsOf: target)) != data else { return false }
        do {
            try FileManager.default.createDirectory(at: websiteIconFolder, withIntermediateDirectories: true)
            try data.write(to: target, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private static func websiteIcon(_ site: WebsiteShortcut) -> NSImage {
        let colors: [NSColor] = [.systemBlue, .systemTeal, .systemIndigo, .systemPurple, .systemPink, .systemGreen]
        let index = (site.name + site.hostLabel).unicodeScalars.reduce(0) { ($0 + Int($1.value)) % colors.count }
        let accent = colors[index]
        let initial = site.name.first.map { String($0).uppercased() } ?? ""
        return NSImage(size: NSSize(width: 96, height: 96), flipped: false) { rect in
            let tile = rect.insetBy(dx: 8, dy: 8)
            let shape = NSBezierPath(roundedRect: tile, xRadius: 19, yRadius: 19)
            let start = accent.blended(withFraction: 0.18, of: .black) ?? accent
            let end = accent.blended(withFraction: 0.59, of: .black) ?? accent
            NSGradient(starting: start, ending: end)?.draw(in: shape, angle: -55)
            NSColor.white.withAlphaComponent(0.25).setStroke()
            shape.lineWidth = 1.3
            shape.stroke()
            let text = NSAttributedString(string: initial, attributes: [
                .font: NSFont.systemFont(ofSize: 43, weight: .semibold),
                .foregroundColor: NSColor.white
            ])
            let size = text.size()
            text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2 - 2))
            let arrow = NSImage(systemSymbolName: "arrow.up.right", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(paletteColors: [.white.withAlphaComponent(0.82)]))
            arrow?.draw(in: NSRect(x: tile.maxX - 25, y: tile.maxY - 25, width: 13, height: 13))
            return true
        }
    }
}
