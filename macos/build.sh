#!/bin/zsh -f
set -eu
setopt pipefail
cd "${0:A:h}"

# This manifest is also used to skip identical installs. Keep it inside
# the signed bundle so it cannot drift independently of the executable.
sources=(Arabic.swift TerminalScope.swift RexTerminal.swift Hover.swift)
fingerprint() {
    shasum -a 256 -- Info.plist build.sh "${sources[@]}" | shasum -a 256 | cut -d ' ' -f1
}
if [[ ${1:-} == --fingerprint ]]; then
    fingerprint
    exit 0
fi
out=${1:-$PWD}
bundle="$out/Rex Arabic Hover.app"
minimum=$(plutil -extract LSMinimumSystemVersion raw Info.plist)
target="$(uname -m)-apple-macosx$minimum"
checks=$(mktemp -d)
trap 'rm -rf -- "$checks"' EXIT
swiftc -swift-version 5 -target "$target" Arabic.swift TerminalScope.swift Checks.swift -o "$checks/test"
"$checks/test"

mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp Info.plist "$bundle/Contents/"
plutil -lint "$bundle/Contents/Info.plist"
swiftc -swift-version 5 -target "$target" -O -warnings-as-errors "${sources[@]}" \
    -o "$bundle/Contents/MacOS/RexArabicHover"
fingerprint > "$bundle/Contents/Resources/source.sha256"
codesign --force --sign - "$bundle"
codesign --verify --strict --verbose=2 "$bundle"
