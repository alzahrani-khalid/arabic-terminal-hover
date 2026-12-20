#!/bin/zsh -f
# Install only the requested component. No administrator access or login item.
set -eu
setopt pipefail
root=${0:A:h}
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
die() { print -ru2 -- "$*"; exit 1; }
usage() {
    cat <<'HELP'
./install.sh                  Install or update the Mac app, then open it
./install.sh --no-launch      Install without opening the app
./install.sh --check          Verify the installed app and report its location
./install.sh --uninstall      Back up and remove the installed Mac app
./install.sh --herdr          Set up a separate Herdr layout and pane mod
./install.sh --rex-shortcut   Add the optional Rex keyboard shortcut
HELP
}

(( $# <= 1 )) || { usage; exit 2; }
mode=${1:-install}
case "$mode" in
    --help|-h) usage; exit 0 ;;
    install|--no-launch|--check|--uninstall|--herdr|--rex-shortcut) ;;
    *) usage; exit 2 ;;
esac
[[ $(uname -s) == Darwin ]] || die "This installer runs on macOS."
(( EUID != 0 )) || die "Run as your own user, without sudo."
[[ ${HOME:-} == /* && -d $HOME && $HOME != / ]] || die "A valid home folder is required."
case "$mode" in
    --herdr|--rex-shortcut) exec /usr/bin/python3 "$root/integrations.py" "$mode" ;;
esac

folder="$HOME/Applications"
name="Rex Arabic Hover.app"
app="$folder/$name"
info="$app/Contents/Info.plist"
sourceInfo="$root/macos/Info.plist"
id=$(plutil -extract CFBundleIdentifier raw "$sourceInfo")
version=$(plutil -extract CFBundleShortVersionString raw "$sourceInfo")
minimum=$(plutil -extract LSMinimumSystemVersion raw "$sourceInfo")
fingerprint="$app/Contents/Resources/source.sha256"
installed=false
if [[ -e $app || -L $app ]]; then
    [[ ! -L $app && -d $app && -f $info && -x $app/Contents/MacOS/RexArabicHover ]] &&
        [[ $(plutil -extract CFBundleIdentifier raw "$info") == "$id" ]] &&
        codesign --verify --strict -R="identifier \"$id\"" "$app" ||
        die "Unrecognized or damaged app at $app. Inspect it and move it aside before installing."
    previous=$(stat -f "%d:%i" "$app")
    installed=true
fi

# Never kill a process by name. A running copy in another directory can
# cause the new menu bar app to exit immediately due to its single-instance guard.
running=$(pgrep -U "$UID" -x RexArabicHover || true)
executables=""
if [[ -n $running ]]; then
    executables=$(ps -ww -p "${running//$'\n'/,}" -o comm= || true)
fi
targetRunning=false
if print -r -- "$executables" | grep -Fxq "$app/Contents/MacOS/RexArabicHover"; then
    targetRunning=true
fi
if [[ $mode == --check ]]; then
    $installed || die "No app installed at $app"
    print -r -- "Verified $(plutil -extract CFBundleShortVersionString raw "$info") at $app"
    if $targetRunning; then
        print "Running. Use the ع menu to check Accessibility access and resume paused previews."
    elif [[ -n $executables ]]; then
        print -r -- "A different copy is open at $executables"
    else
        print -r -- "Open the app from Finder to start it."
    fi
    exit 0
fi
if [[ $mode == --uninstall ]] && ! $installed; then
    print "Nothing to remove."
    exit 0
fi

launch() {
    [[ $mode == --no-launch ]] && return 0
    if $targetRunning; then
        print "Already running. Use the ع menu to check Accessibility access."
        return 0
    fi
    [[ -z $executables ]] || die "Another copy is running. Quit it from the ع menu and open $app."
    open -g "$app"
    print "Look for ع in the menu bar. Grant Rex Arabic Hover Accessibility access when prompted."
    print "In Rex, pause over this phrase: تم حفظ الملف"
}

if [[ $mode != --uninstall ]]; then
    os=$(sw_vers -productVersion)
    (( ${os%%.*} >= ${minimum%%.*} )) || die "This app requires macOS $minimum or later."
    if $installed; then
        existing=$(plutil -extract CFBundleVersion raw "$info")
        incoming=$(plutil -extract CFBundleVersion raw "$sourceInfo")
        [[ $existing == <-> && $incoming == <-> ]] || die "Invalid build version."
        (( existing <= incoming )) || die "A newer build is already installed."
        if [[ -f $fingerprint && $(<"$fingerprint") == $(/bin/zsh -f "$root/macos/build.sh" --fingerprint) ]]; then
            print -r -- "Already up to date at $app"
            launch
            exit 0
        fi
    fi
    xcode-select -p >/dev/null 2>&1 && xcrun --find swiftc >/dev/null 2>&1 ||
        die "Install Apple's command line tools with xcode-select --install, then run this again."
fi
if $targetRunning || [[ $mode == install && -n $executables ]]; then
    die "Quit Rex Arabic Hover from the ع menu, then rerun this command."
fi

mkdir -p "$folder"
stage=$(mktemp -d "$folder/.arabic-hover.XXXXXXXX")
cleanup() {
    if [[ -e $stage/old ]]; then
        if [[ ! -e $app && ! -L $app ]]; then
            mv "$stage/old" "$app" || return
        else
            print -ru2 -- "Previous app preserved in $stage/old"
            return
        fi
    fi
    rm -rf -- "$stage"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

if [[ $mode != --uninstall ]]; then
    print -r -- "Building and testing Rex Arabic Hover $version..."
    /bin/zsh -f "$root/macos/build.sh" "$stage"
    codesign --verify --strict -R="identifier \"$id\"" "$stage/$name"
fi
if $installed; then
    [[ ! -L $app && $(stat -f "%d:%i" "$app") == "$previous" ]] ||
        die "The destination changed during installation. Please retry."
    backups="$HOME/Library/Application Support/Rex Arabic Hover/Backups"
    mkdir -p "$backups"
    archive="$backups/Rex Arabic Hover $(date +%Y%m%d-%H%M%S)-$$.zip"
    ditto -c -k --keepParent "$app" "$archive"
    unzip -tq "$archive" >/dev/null
    print -r -- "Backup saved at $archive"
    mv "$app" "$stage/old"
fi
if [[ $mode == --uninstall ]]; then
    rm -rf -- "$stage/old"
    print "App removed. You can revoke Accessibility access in System Settings."
    exit 0
fi
[[ ! -e $app && ! -L $app ]] || die "The destination changed during installation. Please retry."
mv "$stage/$name" "$app"
rm -rf -- "$stage/old"
print -r -- "Installed at $app"
launch
