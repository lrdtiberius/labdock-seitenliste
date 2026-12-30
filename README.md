# LabDock

LabDock ist eine native Startleiste für macOS 14 oder neuer. Sie bündelt häufig genutzte Programme und Webseiten am Bildschirmrand, damit du sie schnell per Klick erreichst.

## Download und Installation

[LabDock 1.1.2 als ZIP herunterladen](https://github.com/lrdtiberius/labdock-seitenliste/releases/download/v1.1.2/LabDock-1.1.2-Quellcode.zip) · [Release auf GitHub](https://github.com/lrdtiberius/labdock-seitenliste/releases/tag/v1.1.2)

Das ZIP enthält das Xcode-Projekt, den Quellcode, die Programmsymbole und `LabDock-installieren.command`. Xcode baut und signiert die App auf deinem Mac. Der Release-Build enthält Versionen für Apple Silicon und Intel.

### Voraussetzungen

- Ein Mac mit macOS und einer dazu passenden vollständigen Xcode-Installation. Das Projekt ist für Xcode 16 und neuer angelegt. Xcode 16 benötigt mindestens macOS Sonoma 14.5. [Systemanforderungen von Xcode](https://developer.apple.com/xcode/system-requirements/)
- Starte Xcode einmal und schließe die Ersteinrichtung ab. Die gebaute LabDock-App läuft ab macOS 14.

### Automatisch mit der `.command`-Datei installieren

1. Lade das oben verlinkte ZIP nach **Downloads** herunter und entpacke es dort. Öffne den Ordner **LabDock-1.1.2-Quellcode**.
2. Doppelklicke **LabDock-installieren.command**. Das Terminal zeigt den Build an. Sobald **LabDock wurde installiert** erscheint, liegt die App in deinem persönlichen Programme-Ordner `~/Applications`.
3. Öffne im Finder mit **⌘⇧G** den Ordner `~/Applications` und starte **LabDock.app**. Die Startleiste erscheint links am Hauptbildschirm und in der Menüleiste erscheint das LabDock-Symbol.

Wenn du die `.command` über das Terminal starten möchtest, verwende den Pfad zum entpackten Ordner in Downloads.

```sh
cd "$HOME/Downloads/LabDock-1.1.2-Quellcode"
bash ./LabDock-installieren.command
open "$HOME/Applications/LabDock.app"
```

Das Skript akzeptiert optional einen anderen Programme-Ordner als Argument. Für `/Applications` brauchst du dort Schreibrechte.

### Manuell in Xcode installieren

1. Öffne im entpackten Ordner **LabDock.xcodeproj**.
2. Wähle oben in Xcode das Schema **LabDock** und das Ziel **My Mac**.
3. Baue das Projekt über **Product → Build** oder **⌘B**.
4. Klicke im Projektnavigator unter **Products** mit der rechten Maustaste auf **LabDock.app** und wähle **Show in Finder**.
5. Kopiere die App in deinen persönlichen Programme-Ordner `~/Applications` oder den systemweiten Ordner `/Applications` und öffne sie dort.

### Aktualisieren

Beende LabDock über das Menüleistensymbol. Verschiebe das bisherige App-Bundle zur Sicherung in einen anderen Ordner und installiere die neue Version in denselben Programme-Ordner. LabDock liest beim nächsten Start die gespeicherten Verknüpfungen und Einstellungen.

Für einen fertig gebauten öffentlichen macOS-Download sieht Apple eine Developer-ID-Signatur und Notarisierung vor. Dieses ZIP ist für den lokalen Build mit Xcode vorgesehen. [Apple-Dokumentation zur Notarisierung](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

## Verwendung

1. **LabDock starten.** Die Leiste erscheint standardmäßig links am Hauptbildschirm.
2. **Verknüpfungen hinzufügen.** Ziehe eine `.app`- oder `.webloc`-Datei aus dem Finder oder einen Link aus dem Browser auf die Leiste. Über **+** kannst du ein Programm auswählen, Webloc-Dateien importieren oder eine Webadresse eingeben. Beim Dateiimport übernimmt LabDock die Finder-Symbole.
3. **Programme und Webseiten öffnen.** Ein Klick startet das Programm oder holt es in den Vordergrund. Ein Punkt kennzeichnet laufende Programme. Webseiten öffnen sich im Standardbrowser.
4. **Leiste organisieren.** Ziehe Einträge an die gewünschte Position. Zum Entfernen wählst du per Rechtsklick **Aus LabDock entfernen**. Bei längeren Listen kannst du per Mausrad, Trackpad oder Scrollbalken scrollen. Das Plus bleibt unten erreichbar.

## Einstellungen

Über das LabDock-Symbol in der Menüleiste stellst du Bildschirm, Position, Symbolgröße, Abstände und Deckkraft ein. Dort kannst du auch automatisches Einblenden und den Start bei der Anmeldung aktivieren. An gemeinsamen Bildschirmkanten hält die Leiste Abstand, damit der Mauszeiger frei zwischen Monitoren wechseln kann.

[Kurzes Handbuch](HANDBUCH.md)
