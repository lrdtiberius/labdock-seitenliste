import AppKit
import Foundation
import XCTest

final class DockGeometryTests: XCTestCase {
    private let main = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let visible = CGRect(x: 0, y: 56, width: 1440, height: 817)

    func testCompactCenteredDefaultAvoidsSystemAreas() {
        let preferences = DockPreferences()
        let layout = DockLayout(screen: main, visible: visible, neighbors: [], preferences: preferences, count: 6)
        XCTAssertEqual(layout.panel.minX, 14)
        XCTAssertEqual(layout.panel.midY, visible.midY, accuracy: 1)
        XCTAssertEqual(layout.panel.height, preferences.dimensions.panelHeight(6))
        XCTAssertEqual(layout.panel.width, preferences.dimensions.panelWidth)
        XCTAssertTrue(visible.contains(layout.panel))
    }

    func testSharedLeftEdgeIsClearForAnOffsetDisplay() {
        let left = CGRect(x: -1600, y: 140, width: 1600, height: 1000)
        var preferences = DockPreferences()
        preferences.edgeInset = 8
        let layout = DockLayout(screen: main, visible: visible, neighbors: [left], preferences: preferences, count: 10)
        XCTAssertEqual(layout.panel.minX, 28)
        for y in stride(from: 140.0, through: 899, by: 1) {
            let point = CGPoint(x: 1, y: y)
            XCTAssertFalse(layout.panel.contains(point))
            XCTAssertFalse(layout.activationZone.contains(point))
        }
    }

    func testSharedRightEdgeIsClearOnADisplayWithNegativeCoordinates() {
        let left = CGRect(x: -1600, y: -360, width: 1600, height: 1000)
        var preferences = DockPreferences()
        preferences.side = .right
        preferences.alignment = .bottom
        let layout = DockLayout(screen: left, visible: left, neighbors: [main], preferences: preferences, count: 3)
        XCTAssertEqual(layout.panel.maxX, -28)
        XCTAssertEqual(layout.panel.minY, left.minY + 10)
        XCTAssertFalse(layout.activationZone.contains(CGPoint(x: -1, y: layout.handle.midY)))
    }

    func testDisplayAboveDoesNotCountAsASharedSide() {
        let above = CGRect(x: -500, y: 900, width: 1600, height: 1000)
        let layout = DockLayout(screen: main, visible: visible, neighbors: [above], preferences: DockPreferences(), count: 2)
        XCTAssertEqual(layout.panel.minX, 14)
    }

    func testLargeListsAreCappedAndRespectANativeDockAtTheSide() {
        let leftReserved = CGRect(x: 68, y: 0, width: 1372, height: 873)
        var preferences = DockPreferences()
        preferences.alignment = .top
        let layout = DockLayout(screen: main, visible: leftReserved, neighbors: [], preferences: preferences, count: 100)
        XCTAssertEqual(layout.panel.minX, 82)
        XCTAssertEqual(layout.panel.minY, 10)
        XCTAssertEqual(layout.panel.maxY, leftReserved.maxY - 10)
        XCTAssertEqual(layout.panel.width, preferences.dimensions.panelWidth + DockDimensions.scrollbarSpace)
    }

    func testInsertionUsesUpperAndLowerHalvesOfTiles() {
        let dimensions = DockPreferences().dimensions
        XCTAssertEqual(dimensions.insertionIndex(at: 0, count: 2), 0)
        XCTAssertEqual(dimensions.insertionIndex(at: dimensions.rowHeight - 1, count: 2), 1)
        XCTAssertEqual(dimensions.insertionIndex(at: dimensions.rowStride + dimensions.rowHeight - 1, count: 2), 2)
        XCTAssertEqual(dimensions.insertionIndex(at: -10, count: 0), 0)
    }

    func testPassingTheHandleDoesNotRevealAndInteractionKeepsItOpen() {
        var reveal = DockRevealState()
        reveal.update(at: 1.0, nearHandle: true, nearPanel: true, interacting: false)
        reveal.update(at: 1.08, nearHandle: false, nearPanel: false, interacting: false)
        XCTAssertFalse(reveal.isVisible)
        reveal.update(at: 2.0, nearHandle: true, nearPanel: true, interacting: false)
        reveal.update(at: 2.24, nearHandle: true, nearPanel: true, interacting: false)
        XCTAssertTrue(reveal.isVisible)
        reveal.update(at: 3.0, nearHandle: false, nearPanel: false, interacting: true)
        reveal.update(at: 4.0, nearHandle: false, nearPanel: false, interacting: true)
        XCTAssertTrue(reveal.isVisible)
        reveal.update(at: 5.0, nearHandle: false, nearPanel: false, interacting: false)
        reveal.update(at: 5.50, nearHandle: false, nearPanel: false, interacting: false)
        XCTAssertFalse(reveal.isVisible)
    }
}

final class DockScrollTests: XCTestCase {
    @MainActor
    func testLongListScrollsToItsLastShortcutWithAddButtonStillReachable() async throws {
        let suite = "de.lrdtiberius.labdock.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = DockStore(defaults: defaults, catalog: AppCatalog(ownIdentifier: "org.test.dock", roots: []))
        let sites = (1...21).compactMap { WebsiteShortcut("https://example.invalid/\($0)") }.map(DockItem.website)
        XCTAssertTrue(store.add(sites, at: 0))
        let strip = DockStrip(store: store) {}
        strip.frame = NSRect(x: 0, y: 0, width: 94, height: 650)
        strip.update()
        strip.layoutSubtreeIfNeeded()

        let scroll = try XCTUnwrap(strip.subviews.compactMap { $0 as? NSScrollView }.first)
        let document = try XCTUnwrap(scroll.documentView)
        let last = try XCTUnwrap(document.subviews.last)
        let addButton = try XCTUnwrap(strip.subviews.compactMap { $0 as? NSButton }.first)
        XCTAssertTrue(scroll.hasVerticalScroller)
        XCTAssertFalse(scroll.autohidesScrollers)
        XCTAssertEqual(scroll.scrollerStyle, .legacy)
        XCTAssertFalse(scroll.documentVisibleRect.intersects(last.frame))
        XCTAssertTrue(document.scrollToVisible(last.frame))
        XCTAssertTrue(scroll.documentVisibleRect.intersects(last.frame))
        XCTAssertGreaterThanOrEqual(addButton.frame.minY, scroll.frame.maxY)
        XCTAssertTrue(strip.bounds.contains(addButton.frame))
    }
}

final class AppCatalogTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root { try FileManager.default.removeItem(at: root) }
    }

    func testDiscoverBothProgramFoldersAndIgnoreNestedHelpersAndSelf() throws {
        let system = root.appendingPathComponent("Global", isDirectory: true)
        let home = root.appendingPathComponent("Local", isDirectory: true)
        let energy = try fixture("EnergyLab", id: "org.test.energy", in: system)
        _ = try fixture("Fahrtkosten", id: "org.test.travel", in: home)
        _ = try fixture("OtherApp", id: "org.test.other", in: home)
        _ = try fixture("LabDock", id: "org.test.dock", in: system)
        _ = try fixture("HelperLab", id: "org.test.helper", in: energy.appendingPathComponent("Contents/Helpers"))
        let result = AppCatalog(ownIdentifier: "org.test.dock", roots: [system, home]).installed()
        XCTAssertEqual(result.map(\.name), ["EnergyLab", "Fahrtkosten", "OtherApp"])
        XCTAssertEqual(result.filter(\.isLabApp).map(\.name), ["EnergyLab", "Fahrtkosten"])
    }

    func testReplacementWithSameBundleIDAndMoveKeepTheReference() throws {
        let catalog = AppCatalog(ownIdentifier: "org.test.dock", roots: [root])
        let old = try fixture("ExampleLab", id: "org.test.example", in: root)
        let reference = try XCTUnwrap(catalog.record(at: old))
        try FileManager.default.removeItem(at: old)
        _ = try fixture("ExampleLab", id: "org.test.example", in: root)
        XCTAssertEqual(catalog.resolve(reference, installed: [], registeredURL: { nil }), reference)

        try FileManager.default.removeItem(at: old)
        _ = try fixture("ExampleLab", id: "org.test.unrelated", in: root)
        let moved = try fixture("ExampleLab Neu", id: "org.test.example", in: root)
        let result = catalog.resolve(reference, installed: catalog.installed(), registeredURL: { nil })
        XCTAssertEqual(result?.id, reference.id)
        XCTAssertEqual(result?.path, moved.path)
    }

    func testLaunchServicesFallbackVerifiesBundleID() throws {
        let catalog = AppCatalog(ownIdentifier: "org.test.dock", roots: [])
        let app = try fixture("Utility", id: "org.test.utility", in: root)
        let pin = AppReference(bundleIdentifier: "org.test.utility", path: root.appendingPathComponent("Alt.app").path, name: "Alt")
        XCTAssertEqual(catalog.resolve(pin, installed: [], registeredURL: { app })?.path, app.path)
        let other = try fixture("Other", id: "org.test.other", in: root)
        XCTAssertNil(catalog.resolve(pin, installed: [], registeredURL: { other }))
    }

    func testDuplicateDropsAndReorderingAcrossBothEnds() throws {
        let catalog = AppCatalog(ownIdentifier: "org.test.dock", roots: [root])
        let a = DockItem.application(try XCTUnwrap(catalog.record(at: fixture("A", id: "org.test.a", in: root))))
        let b = DockItem.application(try XCTUnwrap(catalog.record(at: fixture("B", id: "org.test.b", in: root))))
        let c = DockItem.application(try XCTUnwrap(catalog.record(at: fixture("C", id: "org.test.c", in: root))))
        let pins = DockOrder.inserting([c, a, c], at: 1, into: [a, b])
        XCTAssertEqual(pins.map(\.id), [a.id, c.id, b.id])
        XCTAssertEqual(DockOrder.moving(a.id, to: 3, in: pins).map(\.id), [c.id, b.id, a.id])
        XCTAssertEqual(DockOrder.moving(b.id, to: 0, in: pins).map(\.id), [b.id, a.id, c.id])
        XCTAssertEqual(DockOrder.moving(a.id, to: 1, in: pins), pins)
    }

    @MainActor
    func testStoreSeedsOnlyOnceAndPersistsSettingsAndChanges() async throws {
        let catalog = AppCatalog(ownIdentifier: "org.test.dock", roots: [root])
        let lab = try fixture("ExampleLab", id: "org.test.lab", in: root)
        let a = try fixture("Utility A", id: "org.test.a", in: root)
        let b = try fixture("Utility B", id: "org.test.b", in: root)
        let suite = "de.lrdtiberius.labdock.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let original = DockStore(defaults: defaults, catalog: catalog)
        XCTAssertEqual(original.pins.compactMap(\.application?.path), [lab.path])
        XCTAssertTrue(original.add([a, b, a], at: 1))
        XCTAssertTrue(original.move("org.test.b", to: 0))
        original.remove("org.test.lab")
        original.preferences.autoHide = true
        original.preferences.side = .right

        let reopened = DockStore(defaults: defaults, catalog: catalog)
        XCTAssertEqual(reopened.pins.compactMap(\.application?.path), [b.path, a.path])
        XCTAssertTrue(reopened.preferences.autoHide)
        XCTAssertEqual(reopened.preferences.side, .right)
        reopened.remove("org.test.a")
        reopened.remove("org.test.b")
        XCTAssertTrue(DockStore(defaults: defaults, catalog: catalog).pins.isEmpty)
    }

    @MainActor
    func testStoreRetainsMissingAppsAndPersistsResolvedPaths() async throws {
        let catalog = AppCatalog(ownIdentifier: "org.test.dock", roots: [root])
        let lab = try fixture("ExampleLab", id: "org.test.lab", in: root)
        let suite = "de.lrdtiberius.labdock.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let original = DockStore(defaults: defaults, catalog: catalog)
        try FileManager.default.removeItem(at: lab)
        original.refreshCatalog()
        XCTAssertEqual(original.pins.compactMap(\.application?.path), [lab.path])
        XCTAssertEqual(original.unavailableIDs, ["org.test.lab"])
        let moved = try fixture("Umbenanntes Lab", id: "org.test.lab", in: root)
        original.refreshCatalog()
        XCTAssertTrue(original.unavailableIDs.isEmpty)
        XCTAssertEqual(original.pins.compactMap(\.application?.path), [moved.path])
        XCTAssertEqual(DockStore(defaults: defaults, catalog: catalog).pins.compactMap(\.application?.path), [moved.path])
    }

    private func fixture(_ name: String, id: String, in folder: URL) throws -> URL {
        let app = folder.appendingPathComponent("\(name).app", isDirectory: true)
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        let executables = contents.appendingPathComponent("MacOS", isDirectory: true)
        try FileManager.default.createDirectory(at: executables, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": id, "CFBundlePackageType": "APPL", "CFBundleExecutable": "fixture"]
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        let executable = executables.appendingPathComponent("fixture")
        try Data().write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        return app
    }
}

final class WebsiteShortcutTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let folder { try FileManager.default.removeItem(at: folder) }
    }

    func testReadsBinaryAndXMLWeblocWithItsFileNameAndFullAddress() throws {
        let address = "http://audio.example.invalid:1700/library?sort=name#albums"
        let binary = try webloc("Audio-Sammlung", address: address, format: .binary)
        let xml = try webloc("Archive", address: address, format: .xml)
        XCTAssertEqual(WebsiteShortcut(file: binary)?.name, "Audio-Sammlung")
        XCTAssertEqual(WebsiteShortcut(file: xml)?.name, "Archive")
        XCTAssertEqual(WebsiteShortcut(file: binary)?.address.absoluteString, address)
        XCTAssertEqual(WebsiteShortcut(file: xml)?.address.absoluteString, address)
    }

    func testRejectsMalformedLinksAndNonWebDestinations() throws {
        let invalid = [
            "https://", "nur-ein-name", "ftp://example.invalid", "file:///tmp/file.txt",
            "javascript:alert(1)", "https://name:value@example.invalid/"
        ]
        for address in invalid { XCTAssertNil(WebsiteShortcut(address), address) }
        let link = try webloc("Ungeeignet", address: "file:///tmp/file.txt", format: .binary)
        XCTAssertNil(WebsiteShortcut(file: link))
        try Data("defekt".utf8).write(to: link)
        XCTAssertNil(WebsiteShortcut(file: link))
    }

    func testDuplicateWebDestinationsKeepFirstNameAndFragmentIsPreserved() throws {
        let first = try XCTUnwrap(WebsiteShortcut("HTTPS://MEDIA.EXAMPLE.INVALID:443", name: "Bibliothek"))
        let same = try XCTUnwrap(WebsiteShortcut("https://media.example.invalid/", name: "Duplikat"))
        let other = try XCTUnwrap(WebsiteShortcut("https://media.example.invalid/#radio"))
        XCTAssertEqual(first.address, same.address)
        XCTAssertEqual(DockOrder.inserting([.website(first), .website(same), .website(other)], at: 0, into: []),
                       [.website(first), .website(other)])
    }

    @MainActor
    func testReadsFileAndBrowserPasteboardEntriesThroughTheDropPath() async throws {
        let file = try webloc("Bibliothek", address: "http://audio.example.invalid:1700/", format: .binary)
        let browser = NSPasteboardItem()
        browser.setString("https://photos.example.invalid/archive", forType: .URL)
        browser.setString("Fotoarchiv", forType: .init("public.url-name"))
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        XCTAssertTrue(pasteboard.writeObjects([file as NSURL, browser]))
        let suite = "de.lrdtiberius.labdock.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = DockStore(defaults: defaults, catalog: AppCatalog(ownIdentifier: "org.test.dock", roots: []),
                              websiteIconFolder: folder.appendingPathComponent("Icons"))
        let entries = store.dropItems(from: pasteboard)
        XCTAssertEqual(entries.map(\.item.name), ["Bibliothek", "Fotoarchiv"])
        XCTAssertTrue(store.addImports(entries, at: 0))
        let repeated = store.dropItems(from: pasteboard)
        XCTAssertEqual(repeated.map(\.item.name), ["Bibliothek"])
        XCTAssertFalse(store.addImports(repeated, at: 0))
    }

    @MainActor
    func testUpgradesLegacyPinsAndRetainsWeblocAfterItsFileIsRemoved() async throws {
        let suite = "de.lrdtiberius.labdock.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let catalog = AppCatalog(ownIdentifier: "org.test.dock", roots: [])
        let a = AppReference(bundleIdentifier: "org.test.a", path: "/Applications/Test A.app", name: "Test A")
        let b = AppReference(bundleIdentifier: "org.test.b", path: "/Applications/Test B.app", name: "Test B")
        let legacy = try PropertyListEncoder().encode([b, a])
        defaults.set(legacy, forKey: "pinnedApplications")
        let icons = folder.appendingPathComponent("Icons")
        let store = DockStore(defaults: defaults, catalog: catalog, websiteIconFolder: icons)
        XCTAssertEqual(store.pins, [.application(b), .application(a)])
        let file = try webloc("Medien", address: "https://media.example.invalid/collection", format: .binary)
        XCTAssertTrue(store.add([file], at: 1))
        let website = store.pins[1]
        XCTAssertTrue(store.move(website.id, to: 0))
        XCTAssertFalse(store.add([file], at: 0))
        try FileManager.default.removeItem(at: file)

        let reopened = DockStore(defaults: defaults, catalog: catalog, websiteIconFolder: icons)
        XCTAssertEqual(reopened.pins, [website, .application(b), .application(a)])
        XCTAssertFalse(reopened.unavailableIDs.contains(website.id))
        reopened.remove(website.id)
        XCTAssertEqual(DockStore(defaults: defaults, catalog: catalog, websiteIconFolder: icons).pins,
                       [.application(b), .application(a)])
        XCTAssertEqual(defaults.data(forKey: "pinnedApplications"), legacy)
    }

    @MainActor
    func testReimportCopiesTheCustomFinderIconWithoutDuplicatingTheWebsite() async throws {
        let suite = "de.lrdtiberius.labdock.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let catalog = AppCatalog(ownIdentifier: "org.test.dock", roots: [])
        let icons = folder.appendingPathComponent("Icons")
        let store = DockStore(defaults: defaults, catalog: catalog, websiteIconFolder: icons)
        let address = "https://audio.example.invalid/"
        let site = try XCTUnwrap(WebsiteShortcut(address, name: "Audiothek"))
        let pin = DockItem.website(site)
        XCTAssertTrue(store.add([pin], at: 0))

        let shortcut = try webloc("Audiothek", address: address, format: .binary)
        let custom = NSImage(size: .init(width: 128, height: 128), flipped: false) { rect in
            NSColor(srgbRed: 0.96, green: 0.10, blue: 0.14, alpha: 1).setFill()
            rect.fill()
            return true
        }
        XCTAssertTrue(NSWorkspace.shared.setIcon(custom, forFile: shortcut.path, options: []))
        XCTAssertTrue(store.add([shortcut], at: 1))
        XCTAssertEqual(store.pins, [pin])
        let snapshot = icons.appendingPathComponent(site.id.uuidString).appendingPathExtension("png")
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: snapshot)))
        let color = try XCTUnwrap(bitmap.colorAt(x: 96, y: 96)?.usingColorSpace(.deviceRGB))
        XCTAssertGreaterThan(color.redComponent - color.greenComponent, 0.55)

        try FileManager.default.removeItem(at: shortcut)
        let reopened = DockStore(defaults: defaults, catalog: catalog, websiteIconFolder: icons)
        XCTAssertEqual(reopened.pins, [pin])
        XCTAssertEqual(reopened.icon(for: pin).size.width, 192, accuracy: 1)
        reopened.remove(pin.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: snapshot.path))
    }

    private func webloc(_ name: String, address: String, format: PropertyListSerialization.PropertyListFormat) throws -> URL {
        let file = folder.appendingPathComponent("\(name).webloc")
        let data = try PropertyListSerialization.data(fromPropertyList: ["URL": address], format: format, options: 0)
        try data.write(to: file)
        return file
    }
}
