#!/bin/zsh
set -eu
cd "$(dirname "$0")"
bundle="Rex Arabic Hover.app"
mkdir -p "$bundle/Contents/MacOS"
cp Info.plist "$bundle/Contents/"
plutil -lint "$bundle/Contents/Info.plist"
checks="$(mktemp -d)"
trap 'rm "$checks/test"; rmdir "$checks"' EXIT
swiftc Arabic.swift TerminalScope.swift Checks.swift -o "$checks/test"
"$checks/test"
swiftc -O -warnings-as-errors Arabic.swift TerminalScope.swift RexTerminal.swift Hover.swift -o "$bundle/Contents/MacOS/RexArabicHover"
codesign --force --sign - "$bundle"
codesign --verify --strict --verbose=2 "$bundle"
