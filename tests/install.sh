#!/bin/zsh -f
# Disposable account, configuration and source trees. Never launch the app.
set -euo pipefail
cd "${0:A:h}/.."
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
export HOME="$sandbox/home with spaces"
export HERDR_APP_HOME="$HOME/.config/herdr-app"
checkout="$sandbox/source with spaces"
mkdir -p "$HOME" "$checkout"
cp -R install.sh integrations.py macos herdr rex "$checkout/"
cd "$checkout"
app="$HOME/Applications/Rex Arabic Hover.app"
bin="$app/Contents/MacOS/RexArabicHover"
backup="$HOME/Library/Application Support/Rex Arabic Hover/Backups"

must_fail() {
    if "$@" >"$sandbox/error" 2>&1; then
        echo "Unexpected success: $*" >&2
        exit 1
    fi
}

must_fail ./install.sh --unknown
must_fail ./install.sh --check
./install.sh --no-launch
./install.sh --check
codesign --verify --strict "$app"
original=$(stat -f '%i' "$bin")
./install.sh --no-launch
[[ $(stat -f '%i' "$bin") == "$original" && ! -d $backup ]]

# A compiler error must leave the old app in place.
cp macos/Hover.swift "$sandbox/good.swift"
echo 'invalid syntax!' >> macos/Hover.swift
must_fail ./install.sh --no-launch
[[ $(stat -f '%i' "$bin") == "$original" ]]
codesign --verify --strict "$app"
cp "$sandbox/good.swift" macos/Hover.swift
echo '// New release' >> macos/Hover.swift
./install.sh --no-launch
[[ $(stat -f '%i' "$bin") != "$original" ]]
archives=("$backup"/*.zip)
[[ ${#archives} == 1 ]]
ditto -x -k "$archives[1]" "$sandbox/restore"
codesign --verify --strict "$sandbox/restore/Rex Arabic Hover.app"
./install.sh --uninstall
[[ ! -e $app ]]
./install.sh --uninstall

# Protect unrelated names and symlinks, even when asked to uninstall.
mkdir -p "$app"
touch "$app/other"
must_fail ./install.sh --no-launch
must_fail ./install.sh --uninstall
[[ -e $app/other ]]
mv "$app" "$sandbox/foreign"
ln -s "$sandbox/foreign" "$app"
must_fail ./install.sh --no-launch
must_fail ./install.sh --uninstall
[[ -L $app && -e $app/other ]]
echo "Passed fresh install, repeat, failed build, upgrade, backup, uninstall and conflict checks"

config="$HOME/.config/rex"
mkdir -p "$config"
printf '%s' '-- user setting' > "$config/init.lua"
./install.sh --rex-shortcut
./install.sh --rex-shortcut
grep -q '^-- user setting$' "$config/init.lua"
[[ $(grep -c '^require("arabic_preview")$' "$config/init.lua") == 1 ]]
saved=("$config"/init.lua.before-hover-*)
[[ ${#saved} == 1 && $(<"$saved[1]") == '-- user setting' ]]
echo '-- edited' >> "$config/arabic_preview.lua"
must_fail ./install.sh --rex-shortcut
grep -q '^-- edited$' "$config/arabic_preview.lua"
echo "Passed keyboard shortcut and configuration preservation checks"

# A checker stand-in exercises the installer on machines without Herdr.
mkdir -p "$sandbox/bin" "$HERDR_APP_HOME"/{layouts,mods}
export PATH="$sandbox/bin:$PATH"
cat > "$sandbox/bin/herdr-app" <<'SH'
#!/bin/sh
test "$1" = check && test -s "$2/main.js" && test -s "$2/weights.js" && test -z "$FAIL_CHECK"
SH
chmod +x "$sandbox/bin/herdr-app"
cd "$HERDR_APP_HOME"
cat > layouts/main.json <<'JSON'
{"id":"work","type":"column","children":[
  {"id":"work-body","type":"row","children":[
    {"id":"main","type":"block","content":{"tab":"active","pane":{"header":{"content":{"mod":"sheet-pane"}}}}}
  ]},
  {"id":"work-bottom","type":"row","size":{"px":8}}
]}
JSON
cp layouts/main.json "$sandbox/original"
must_fail env FAIL_CHECK=1 "$checkout/install.sh" --herdr
[[ ! -e layouts/arabic-hover.json && ! -e mods/arabic-pane ]]
"$checkout/install.sh" --herdr
"$checkout/install.sh" --herdr
cmp layouts/main.json "$sandbox/original"
/usr/bin/python3 - <<'PY'
import json
with open("layouts/arabic-hover.json") as handle:
    work = json.load(handle)["children"]
assert work[-1]["id"] == "arabic-hover-edge"
assert work[0]["children"][0]["content"]["pane"]["header"]["content"]["mod"] == "arabic-pane"
PY
echo '// edited' >> mods/arabic-pane/main.js
must_fail "$checkout/install.sh" --herdr
grep -q '^// edited$' mods/arabic-pane/main.js
echo "Passed Herdr layout, failed checker, repeat install and local edit checks"
