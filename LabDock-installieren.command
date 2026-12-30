#!/bin/bash
set -euo pipefail

if [[ "${1:-}" == "--help" ]]; then
    printf '%s\n' 'Aufruf: LabDock-installieren.command [Programme-Ordner]'
    exit 0
fi
if [[ "$#" -gt 1 ]]; then
    printf '%s\n' 'Gib höchstens einen Programme-Ordner an.' >&2
    exit 2
fi

script_dir="$(cd "$(dirname "$0")" && pwd -P)"
project_dir="$script_dir"
if [[ ! -f "$project_dir/LabDock.xcodeproj/project.pbxproj" ]]; then
    project_dir="$HOME/Downloads/LabDock-1.1.2-Quellcode"
fi
if [[ ! -f "$project_dir/LabDock.xcodeproj/project.pbxproj" ]]; then
    printf '%s\n' 'Entpacke LabDock-1.1.2-Quellcode.zip im Ordner Downloads und starte die Installation dort erneut.' >&2
    exit 1
fi

if [[ -z "${DEVELOPER_DIR:-}" && -x /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild ]] &&
   ! /usr/bin/xcodebuild -version >/dev/null 2>&1; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
if ! /usr/bin/xcodebuild -version >/dev/null 2>&1; then
    printf '%s\n' 'Installiere Xcode und starte es einmal, um die Einrichtung abzuschließen.' >&2
    exit 1
fi

applications_dir="${1:-$HOME/Applications}"
/bin/mkdir -p -- "$applications_dir"
applications_dir="$(cd -- "$applications_dir" && pwd -P)"
destination="$applications_dir/LabDock.app"
if [[ -e "$destination" || -L "$destination" ]]; then
    printf 'Unter %s liegt bereits eine App. Folge dem Abschnitt „Aktualisieren“ in der README.\n' "$destination" >&2
    exit 1
fi

build_dir="$project_dir/.build"
printf '%s\n' 'LabDock wird mit Xcode gebaut …'
/usr/bin/xcodebuild -quiet -project "$project_dir/LabDock.xcodeproj" -scheme LabDock \
    -configuration Release -destination 'generic/platform=macOS' -derivedDataPath "$build_dir" build

stage="$(/usr/bin/mktemp -d "$applications_dir/.labdock-install.XXXXXX")"
cleanup() {
    /bin/rm -r -- "$stage"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
staged_app="$stage/LabDock.app"
/usr/bin/ditto "$build_dir/Build/Products/Release/LabDock.app" "$staged_app"
/usr/bin/codesign --verify --deep --strict "$staged_app"
/bin/mv -n "$staged_app" "$applications_dir/"
if [[ -e "$staged_app" ]]; then
    printf '%s\n' 'Der Zielpfad ist inzwischen belegt. Folge dem Abschnitt „Aktualisieren“ in der README.' >&2
    exit 1
fi

printf '\nLabDock wurde installiert.\n%s\n' "$destination"
printf '%s\n' 'Öffne LabDock.app im Finder. Die Einstellungen erreichst du über die Menüleiste.'
