# Arabic Terminal Hover

Some terminals show Arabic letters separately or in reverse order. Hover over a word to read the phrase from right to left with the letters joined correctly. The preview preserves vowel marks and number order without changing the terminal output.

![Illustration of a terminal log with disconnected Arabic letters in reverse order. The popup under the pointer reads تم حفظ الملف, meaning “File saved”.](docs/arabic-hover.png)

## Platform support

macOS is the only platform tested so far. The standalone app requires macOS 27 or later.

| Component | macOS | Windows | Linux |
| --- | --- | --- | --- |
| Automatic Arabic Hover (standalone app) | ✅ Tested | ❌ Unsupported | ❌ Unsupported |
| Herdr integration | ✅ Tested | Untested | Untested |
| Rex keyboard shortcut | ✅ Tested | Untested | Untested |

## Quick start

| Where you work | What to use | How to open the preview |
| --- | --- | --- |
| Rex on macOS | [Mac menu bar app](#mac-menu-bar-app) | Pause for about a third of a second |
| Herdr desktop | [Herdr pane mod](herdr/README.md) | Pause over a word. Hold **⌥ Option** while hovering to switch reading order |
| Rex, using the keyboard | [Optional Lua action](#rex-keyboard-shortcut) | Press **⌘⌥A** for recent Arabic lines |

The Mac app and Herdr mod run independently. Both work with macOS Hover Text turned off.

## Mac menu bar app

The build targets macOS 27 or later and uses Swift and AppKit. Install the Xcode command line tools, then run these commands from the repository root.

```sh
zsh macos/build.sh
open "macos/Rex Arabic Hover.app"
```

The build runs the Swift checks and signs the app locally. Grant the app Accessibility access when prompted. On the tested Mac, the permission appears under **System Settings → Privacy & Security → Device Control and Data Access**. Rebuilding the app can require granting access again.

Open Rex and hover over an Arabic word. Use the **ع** menu to pause or quit. The app starts manually.

The helper checks the frontmost app, the owner of the window under the pointer, and the terminal accessibility element. [TerminalScope.swift](macos/TerminalScope.swift) lists recognized bundle identifiers. Other terminals need to expose readable text through Accessibility. An identifier alone does not guarantee that hover will work. Herdr uses its own [pane mod](herdr/README.md).

## Rex keyboard shortcut

To enable the optional command, copy [arabic_preview.lua](rex/arabic_preview.lua) into `~/.config/rex/`. Add this line to the existing `~/.config/rex/init.lua`.

```lua
require("arabic_preview")
```

Reload the Rex configuration. Press **⌘⌥A** to open recent Arabic output, then press **Return** on a result to see its original line. The action reads the tail of the focused terminal only when invoked.

## Privacy and limits

The previews run locally. They do not use screenshots, the clipboard, a network service, or a terminal transcript log. The Mac helper has a system-level permission and restricts its own reads to supported terminal apps. The Herdr mod uses the terminal cells available inside Herdr.

Both hover previews work one terminal row at a time. Font metrics, zoom, wide characters and wrapping can affect which word is picked. Herdr estimates whether the program has already reordered the letters. Use the Option override for ambiguous words.

## Verification

The [Mac build](macos/build.sh) checks app filtering, secure fields, overlapping windows, Arabic text handling, text layout and popup placement. The [Herdr checks](herdr/README.md#checks) use synthetic terminal rows to exercise direction, positioning and dismissal. Both components were tested on macOS 27.2.1.
