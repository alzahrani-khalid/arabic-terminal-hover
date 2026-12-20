# Arabic Terminal Hover

Some terminals show Arabic letters separately or in reverse order. Hover over a word to read the phrase from right to left with the letters joined correctly. The preview preserves vowel marks and number order without changing the terminal output.

![Illustration of a terminal log with disconnected Arabic letters in reverse order. The popup under the pointer reads تم حفظ الملف, meaning “File saved”.](docs/arabic-hover.png)

## Install on macOS

**Rex and other supported terminals** · macOS 13 or later · Apple silicon or Intel

Paste the whole block into Terminal. The [installer](install.sh) builds and tests [v0.4.0](https://github.com/alzahrani-khalid/arabic-terminal-hover/releases/tag/v0.4.0) locally, signs the app on your Mac, and opens it from `~/Applications`. Run it as your normal user.

```sh
hover_src=$(mktemp -d) &&
git -c advice.detachedHead=false clone -q --depth 1 --branch v0.4.0 \
  https://github.com/alzahrani-khalid/arabic-terminal-hover.git "$hover_src" &&
"$hover_src/install.sh"
```

If macOS offers to install developer tools, finish that step and paste the block again. You can also run `xcode-select --install` to install [Apple’s Command Line Tools](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools/).

1. Look for **ع** in the menu bar. When prompted, allow **Rex Arabic Hover** in **System Settings → Privacy & Security → Accessibility**. Some macOS versions label this **Device Control and Data Access**.
2. In Rex, run `echo 'تم حفظ الملف'` and hover over the Arabic output. The popup should appear in about a third of a second.
3. Move the pointer away to dismiss the preview. Use **ع** to pause or quit. After signing out or restarting, open **Rex Arabic Hover** from your Applications folder.

**Herdr users** can skip the Mac app and follow the [Herdr setup](herdr/README.md#install). For a keyboard-only alternative in Rex, see [Rex keyboard shortcut](#rex-keyboard-shortcut).

### Download instead of cloning

Download the [source ZIP](https://github.com/alzahrani-khalid/arabic-terminal-hover/releases/download/v0.4.0/arabic-terminal-hover-0.4.0.zip) and unzip it. In Terminal, type `cd` followed by a space, drag in the extracted folder, and press Return. Run `zsh install.sh`. This release builds on your Mac and includes no precompiled app.

## Platform support

Live hover was tested on macOS 27.2.1. See [automated installation checks](https://github.com/alzahrani-khalid/arabic-terminal-hover/actions/workflows/install.yml) for other macOS versions.

| Component | macOS | Windows | Linux |
| --- | --- | --- | --- |
| Automatic Arabic Hover (standalone app) | ✅ Tested | ❌ Unsupported | ❌ Unsupported |
| Herdr integration | ✅ Tested | Untested | Untested |
| Rex keyboard shortcut | ✅ Tested | Untested | Untested |

## Updates and troubleshooting

To run installer commands after using the quick install block, enter `cd "$hover_src"` in the same terminal window. For a permanent source folder, use the ZIP above.

- **Update** — Quit the helper from **ع** and run the current install block again. An unchanged build keeps its existing signature. A replacement build may require granting Accessibility access again.
- **No popup** — Check the status in **ع**. If it says **Access needed**, select **Accessibility Access…**. If access already appears enabled, turn it off and on again for the installed copy. Click the terminal window and pause over an Arabic word in the terminal text area.
- **Multiple copies** — Quit the old one before installing. Keep the new app in `~/Applications`. From the extracted project folder, `./install.sh --check` verifies the installed app and reports which copy is running.
- **Remove** — Quit the app, then run `./install.sh --uninstall` from the project folder or move the app to the Trash. Revoke its Accessibility permission in System Settings. Optional integrations are separate.
- **Restore** — Before an upgrade or scripted removal, the installer saves the previous app in `~/Library/Application Support/Rex Arabic Hover/Backups/`. Quit the helper, move the current copy aside, and extract the desired backup into `~/Applications`.

## Rex keyboard shortcut

For keyboard access to recent Arabic lines, run `./install.sh --rex-shortcut` from the project folder. This installs the optional [Lua action](rex/arabic_preview.lua) and adds `require("arabic_preview")` to `~/.config/rex/init.lua`. The installer backs up the existing configuration before changing it. Reload Rex and press **⌘⌥A**. Press **Return** on a result to see its original line.

For manual setup, copy the Lua file to `~/.config/rex/` and add the same line to `init.lua`. To remove it, delete that line and the copied file, then reload Rex.

## Privacy and limits

The Mac helper only considers [recognized terminal apps](macos/TerminalScope.swift) and needs them to expose accessible text. Some terminal views do not. The helper also verifies the window under the pointer when transparent overlays are present.

The previews run locally. They do not use screenshots, the clipboard, a network service, or a terminal transcript log. The Mac helper has a system-level permission and restricts its own reads to supported terminal apps. The Herdr mod uses the terminal cells available inside Herdr.

Both hover previews work one terminal row at a time. Font metrics, zoom, wide characters and wrapping can affect which word is picked. Herdr estimates whether the program has already reordered the letters. Use the Option override for ambiguous words.

## Verification

Run `./tests/install.sh` on a Mac to test installation, updates, rollback protection, removal and optional integration setup in a disposable home directory. This never launches the menu bar app.

The [Mac build](macos/build.sh) checks app filtering, secure fields, overlapping windows, Arabic text handling, text layout and popup placement. The [Herdr checks](herdr/README.md#checks) use synthetic terminal rows to exercise direction, positioning and dismissal.
