import Foundation

struct AppReference: Identifiable, Codable, Equatable {
    var id: String { bundleIdentifier.lowercased() }
    let bundleIdentifier: String
    let path: String
    let name: String

    var url: URL { URL(fileURLWithPath: path, isDirectory: true) }

    var isLabApp: Bool {
        [name, url.deletingPathExtension().lastPathComponent].contains { candidate in
            let product = candidate.lowercased()
            return product.hasSuffix("lab") || product == "aiapp"
                || product == "fahrtkosten" || product == "fahrtkosten-app"
        }
    }
}

struct AppCatalog {
    static var standardRoots: [URL] {
        [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true)
        ]
    }

    let ownIdentifier: String
    var roots = Self.standardRoots

    func record(at url: URL) -> AppReference? {
        guard url.isFileURL, url.pathExtension.lowercased() == "app" else { return nil }
        let path = url.standardizedFileURL
        let bundle = path.resolvingSymlinksInPath()
        guard let resources = try? bundle.resourceValues(forKeys: [.isDirectoryKey, .volumeIsLocalKey]),
              resources.isDirectory == true, resources.volumeIsLocal == true,
              let data = try? Data(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")),
              let info = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
              let identifier = info["CFBundleIdentifier"] as? String,
              !identifier.isEmpty, identifier.caseInsensitiveCompare(ownIdentifier) != .orderedSame,
              (info["CFBundlePackageType"] as? String ?? "APPL") == "APPL",
              let executable = info["CFBundleExecutable"] as? String, !executable.isEmpty,
              FileManager.default.isExecutableFile(
                atPath: bundle.appendingPathComponent("Contents/MacOS").appendingPathComponent(executable).path
              ) else { return nil }

        let localized = try? path.resourceValues(forKeys: [.localizedNameKey]).localizedName
        let filename = localized ?? path.lastPathComponent
        let name = (filename as NSString).pathExtension.lowercased() == "app"
            ? (filename as NSString).deletingPathExtension
            : filename
        return AppReference(bundleIdentifier: identifier, path: path.path, name: name)
    }

    func installed() -> [AppReference] {
        var catalog: [String: AppReference] = [:]
        for root in roots {
            guard let urls = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            for case let url as URL in urls where url.pathExtension.lowercased() == "app" {
                urls.skipDescendants()
                if let app = record(at: url), catalog[app.id] == nil {
                    catalog[app.id] = app
                }
            }
        }
        return catalog.values.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }

    func resolve(_ app: AppReference, installed: [AppReference], registeredURL: () -> URL?) -> AppReference? {
        if let stored = record(at: app.url), stored.id == app.id { return stored }
        if let candidate = installed.first(where: { $0.id == app.id }),
           let current = record(at: candidate.url), current.id == app.id { return current }
        if let registered = registeredURL(), let current = record(at: registered), current.id == app.id {
            return current
        }
        return nil
    }
}
