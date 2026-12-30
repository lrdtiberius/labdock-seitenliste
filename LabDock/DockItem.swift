import Foundation

struct WebsiteShortcut: Equatable, Codable {
    let id: UUID
    let name: String
    let address: URL

    var hostLabel: String {
        let host = address.host(percentEncoded: false) ?? ""
        return address.port.map { "\(host):\($0)" } ?? host
    }

    init?(_ address: String, name: String? = nil) {
        guard let url = Self.webAddress(address), let host = url.host(percentEncoded: false) else { return nil }
        let title = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.id = UUID()
        self.name = title.isEmpty ? host : title
        self.address = url
    }

    init?(file: URL) {
        guard file.isFileURL, file.pathExtension.lowercased() == "webloc" else { return nil }
        let local = file.resolvingSymlinksInPath()
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .volumeIsLocalKey]
        guard let resources = try? local.resourceValues(forKeys: keys),
              resources.isRegularFile == true, resources.volumeIsLocal == true,
              let handle = try? FileHandle(forReadingFrom: local) else { return nil }
        defer { try? handle.close() }
        let maximumSize = 64 * 1024
        guard let data = try? handle.read(upToCount: maximumSize + 1), data.count <= maximumSize,
              let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
              let address = plist["URL"] as? String else { return nil }
        self.init(address, name: file.deletingPathExtension().lastPathComponent)
    }

    static func webAddress(_ address: String) -> URL? {
        let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var parts = URLComponents(string: text), let scheme = parts.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil else { return nil }
        parts.scheme = scheme
        parts.host = host.lowercased()
        if parts.port == (scheme == "https" ? 443 : 80) { parts.port = nil }
        if parts.percentEncodedPath.isEmpty { parts.percentEncodedPath = "/" }
        return parts.url
    }
}

enum DockItem: Identifiable, Equatable, Codable {
    enum Destination: Hashable {
        case application(String)
        case website(URL)
    }

    case application(AppReference)
    case website(WebsiteShortcut)

    var id: String {
        switch self {
        case .application(let app): app.id
        case .website(let site): "web:\(site.id.uuidString.lowercased())"
        }
    }

    var name: String {
        switch self {
        case .application(let app): app.name
        case .website(let site): site.name
        }
    }

    var application: AppReference? {
        if case .application(let app) = self { return app }
        return nil
    }

    var destination: Destination {
        switch self {
        case .application(let app): .application(app.id)
        case .website(let site): .website(site.address)
        }
    }
}

enum DockOrder {
    static func additions(_ candidates: [DockItem], to existing: [DockItem]) -> [DockItem] {
        var known = Set(existing.map(\.destination))
        return candidates.filter { known.insert($0.destination).inserted }
    }

    static func inserting(_ candidates: [DockItem], at index: Int, into existing: [DockItem]) -> [DockItem] {
        var result = existing
        result.insert(contentsOf: additions(candidates, to: existing), at: min(max(index, 0), existing.count))
        return result
    }

    static func moving(_ id: String, to index: Int, in existing: [DockItem]) -> [DockItem] {
        guard let current = existing.firstIndex(where: { $0.id == id }) else { return existing }
        let target = min(max(index, 0), existing.count)
        var result = existing
        let item = result.remove(at: current)
        result.insert(item, at: target > current ? target - 1 : target)
        return result
    }
}
