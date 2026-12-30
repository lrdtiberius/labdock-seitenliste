import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class SettingsNavigation: ObservableObject {
    enum Tab: String, CaseIterable {
        case appearance = "Darstellung"
        case shortcuts = "Verknüpfungen"
        case general = "Allgemein"
    }

    enum Picker: String, Identifiable {
        case programs, website
        var id: String { rawValue }
    }

    @Published var tab = Tab.appearance
    @Published var picker: Picker?
}

struct SettingsView: View {
    @ObservedObject var store: DockStore
    @ObservedObject var navigation: SettingsNavigation

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
                Text("LabDock")
                    .font(.title2.weight(.semibold))
                Spacer()
                Picker("Einstellungen", selection: $navigation.tab) {
                    ForEach(SettingsNavigation.Tab.allCases, id: \.self) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 330)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)

            Divider()
            switch navigation.tab {
            case .appearance: appearance
            case .shortcuts: shortcuts
            case .general: general
            }

            Divider()
            HStack(spacing: 12) {
                Text("Made by Lrd. Tiberius")
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")")
                    .foregroundStyle(.tertiary)
                Spacer()
                Link("☕ Buy me a coffee", destination: URL(string: "https://www.paypal.com/paypalme/SebastianM207")!)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 24)
            .padding(.vertical, 11)
        }
        .frame(minWidth: 570, minHeight: 535)
        .sheet(item: $navigation.picker) { picker in
            switch picker {
            case .programs:
                AppPicker(store: store) { navigation.picker = nil }
            case .website:
                WebsitePicker(store: store) { navigation.picker = nil }
            }
        }
    }

    private var appearance: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                GroupBox("Position") {
                    VStack(spacing: 12) {
                        HStack(spacing: 16) {
                            Picker("Seite", selection: $store.preferences.side) {
                                ForEach(DockSide.allCases, id: \.self) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            Picker("Ausrichtung", selection: $store.preferences.alignment) {
                                ForEach(DockAlignment.allCases, id: \.self) { Text($0.title).tag($0) }
                            }
                        }
                        Picker("Bildschirm", selection: $store.preferences.display) {
                            Text("Hauptbildschirm").tag(DockPreferences.primaryDisplay)
                            Text("Alle Bildschirme").tag(DockPreferences.allDisplays)
                            if !hasCurrentDisplay {
                                Text("Getrennter Bildschirm").tag(store.preferences.display)
                            }
                            Divider()
                            ForEach(store.displays) { Text($0.name).tag($0.id) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(9)
                }

                GroupBox("Größe und Abstände") {
                    VStack(spacing: 9) {
                        SettingSlider("Symbolgröße", value: $store.preferences.iconSize, in: DockPreferences.iconSizes)
                        SettingSlider("Symbolabstand", value: $store.preferences.spacing, in: DockPreferences.spacings)
                        SettingSlider("Randabstand", value: $store.preferences.edgeInset, in: DockPreferences.edgeInsets)
                        SettingSlider("Deckkraft", value: $store.preferences.opacity, in: DockPreferences.opacities, percent: true)
                    }
                    .padding(9)
                }
                Text("An einem Übergang zwischen Bildschirmen hält LabDock mindestens 28 Punkte Abstand zur Kante.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(21)
        }
        .frame(maxHeight: .infinity)
    }

    private var hasCurrentDisplay: Bool {
        let current = store.preferences.display
        return current == DockPreferences.primaryDisplay || current == DockPreferences.allDisplays
            || store.displays.contains { $0.id == current }
    }

    private var shortcuts: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Spacer()
                Button {
                    store.refreshCatalog()
                    navigation.picker = .programs
                } label: {
                    Label("Programme hinzufügen …", systemImage: "plus")
                }
                Button {
                    navigation.picker = .website
                } label: {
                    Label("Webseite hinzufügen …", systemImage: "link")
                }
            }

            if store.pins.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "square.stack")
                        .font(.title)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("Keine Verknüpfungen in der Startleiste")
                        .font(.headline)
                    Text("Wähle ein Programm oder eine Webseite aus.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(store.pins) { item in
                    HStack(spacing: 9) {
                        switch item {
                        case .application(let app):
                            programLabel(app, store: store)
                        case .website(let site):
                            shortcutLabel(name: site.name, details: "Webseite · \(site.hostLabel)", icon: store.icon(for: item))
                        }
                        Spacer()
                        Button {
                            store.remove(item.id)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Aus LabDock entfernen")
                        .accessibilityLabel("\(item.name) aus LabDock entfernen")
                    }
                    .padding(.vertical, 2)
                }
                .listStyle(.bordered)
            }
            Text("Ziehe Programme, .webloc-Dateien oder Browserlinks auf die Startleiste.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(21)
        .frame(maxHeight: .infinity)
    }

    private var general: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                GroupBox("Startleiste") {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Startleiste anzeigen", isOn: $store.preferences.isEnabled)
                        VStack(alignment: .leading, spacing: 5) {
                            Toggle("Automatisch ein- und ausblenden", isOn: $store.preferences.autoHide)
                            Text("Halte den Zeiger kurz über die schmale Markierung, um die Leiste zu öffnen.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.leading, 20)
                        }
                        Toggle("Auch in Vollbild-Spaces anzeigen", isOn: $store.preferences.showInFullScreen)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                LoginSettings(reportError: store.reportError)
            }
            .padding(21)
        }
        .frame(maxHeight: .infinity)
    }
}

private struct SettingSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let percent: Bool

    init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, percent: Bool = false) {
        self.title = title
        _value = value
        self.range = range
        self.percent = percent
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .frame(width: 105, alignment: .leading)
            Slider(value: Binding(get: { value }, set: {
                let factor = percent ? 100.0 : 1.0
                value = ($0 * factor).rounded() / factor
            }), in: range) { Text(title) }
                .labelsHidden()
                .accessibilityLabel(title)
            Text(percent ? value.formatted(.percent.precision(.fractionLength(0))) : "\(Int(value.rounded())) pt")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 52, alignment: .trailing)
        }
    }
}

private struct AppPicker: View {
    @ObservedObject var store: DockStore
    let done: () -> Void
    @State private var search = ""

    private var apps: [AppReference] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return store.installed }
        return store.installed.filter { $0.name.localizedStandardContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Programme hinzufügen")
                .font(.headline)
            TextField("Programme suchen", text: $search)
                .textFieldStyle(.roundedBorder)
            if apps.isEmpty {
                Text(search.isEmpty ? "Keine installierten Programme gefunden." : "Keine passenden Programme gefunden.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(apps) { app in
                    HStack(spacing: 10) {
                        programLabel(app, store: store)
                        Spacer()
                        if store.pins.contains(where: { $0.id == app.id }) {
                            Label("Hinzugefügt", systemImage: "checkmark")
                                .foregroundStyle(.secondary)
                        } else {
                            Button("Hinzufügen") { store.add([app.url], at: store.pins.count) }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("\(app.name) hinzufügen")
                        }
                    }
                    .padding(.vertical, 2)
                }
                .listStyle(.bordered)
            }
            HStack {
                Spacer()
                Button("Fertig", action: done)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 493, height: 372)
    }
}

private struct WebsitePicker: View {
    @ObservedObject var store: DockStore
    let done: () -> Void
    @State private var address = ""
    @State private var name = ""
    @State private var message: String?
    @State private var showFiles = false

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Webseite hinzufügen")
                .font(.headline)
            TextField("Webadresse", text: $address, prompt: Text("https://example.com"))
                .accessibilityIdentifier("website.address")
            TextField("Name (optional)", text: $name)
            if let message {
                Text(message)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Webloc-Dateien auswählen …") { showFiles = true }
                Spacer()
                Button("Abbrechen", action: done).keyboardShortcut(.cancelAction)
                Button("Hinzufügen", action: addAddress)
                    .keyboardShortcut(.defaultAction)
                    .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(20)
        .frame(width: 510)
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [UTType(filenameExtension: "webloc") ?? .data],
                      allowsMultipleSelection: true, onCompletion: importFiles)
    }

    private func addAddress() {
        guard let site = WebsiteShortcut(address, name: name) else {
            message = "Gib eine vollständige Webadresse mit http:// oder https:// ein."
            return
        }
        add([.website(site)])
    }

    private func importFiles(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            let granted = urls.filter { $0.startAccessingSecurityScopedResource() }
            defer { granted.forEach { $0.stopAccessingSecurityScopedResource() } }
            let imports = urls.compactMap(store.importItem(at:))
            guard !imports.isEmpty else {
                message = "Die Auswahl enthält keine gültige Webloc-Datei."
                return
            }
            if store.addImports(imports, at: store.pins.count) {
                done()
            } else {
                message = "Diese Webseiten stehen bereits in der Startleiste."
            }
        case .failure(let error):
            if (error as NSError).code != NSUserCancelledError {
                message = "Die ausgewählten Dateien konnten nicht gelesen werden."
            }
        }
    }

    private func add(_ items: [DockItem]) {
        if store.add(items, at: store.pins.count) {
            done()
        } else {
            message = "Diese Webseiten stehen bereits in der Startleiste."
        }
    }
}

@MainActor
private func programLabel(_ app: AppReference, store: DockStore) -> some View {
    let details = store.unavailableIDs.contains(app.id) ? "Programm fehlt" : app.url.deletingLastPathComponent().path(percentEncoded: false)
        .replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")
    return shortcutLabel(name: app.name, details: details, icon: store.icon(for: app))
}

private func shortcutLabel(name: String, details: String, icon: NSImage) -> some View {
    HStack(spacing: 9) {
        Image(nsImage: icon)
            .resizable()
            .frame(width: 30, height: 30)
            .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
            Text(name).lineLimit(1)
            Text(details)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

private struct LoginSettings: View {
    let reportError: ((String, String) -> Void)?
    @State private var status = SMAppService.mainApp.status

    var body: some View {
        GroupBox("Anmeldung") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Bei der Anmeldung starten", isOn: Binding(
                    get: { status == .enabled || status == .requiresApproval },
                    set: setLogin
                ))
                if status == .requiresApproval {
                    Text("Erlaube den Start von LabDock in den macOS-Anmeldeobjekten.")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    Button("Anmeldeobjekte öffnen") { SMAppService.openSystemSettingsLoginItems() }
                }
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { status = SMAppService.mainApp.status }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = SMAppService.mainApp.status
        }
    }

    private func setLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        defer { status = service.status }
        do {
            if enabled { try service.register() }
            else { try service.unregister() }
        } catch {
            if service.status != .requiresApproval {
                reportError?("LabDock konnte das Anmeldeobjekt nicht ändern.", error.localizedDescription)
            }
        }
    }
}
