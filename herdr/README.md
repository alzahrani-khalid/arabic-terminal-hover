# Arabic hover for Herdr

This mod reads terminal cells inside Herdr desktop and shows a temporary Arabic preview. It works independently of the Mac menu bar app. The integration was tested with Herdr 0.1.21 and a custom layout with a persistent top pane header.

## Install

Open Herdr desktop once, then paste the following block into Terminal. This uses the Herdr checker and Python 3 from Apple’s command line tools. It does not install the Mac menu bar app.

```sh
hover_src=$(mktemp -d) &&
git -c advice.detachedHead=false clone -q --depth 1 --branch v0.4.0 \
  https://github.com/alzahrani-khalid/arabic-terminal-hover.git "$hover_src" &&
"$hover_src/install.sh" --herdr
```

If you already have the source, run `./install.sh --herdr` from its root. The installer checks the mod and creates a separate **arabic-hover** layout from Herdr’s stock main layout. It keeps your current layout unchanged. Press **Control-Shift-L** in Herdr to cycle to **arabic-hover**. Hover over an Arabic word to test it. Use the same shortcut to switch back.

To remove the optional setup, switch back to your original layout. Move `layouts/arabic-hover.json` and `mods/arabic-pane` out of the Herdr configuration folder if you no longer use them in any layout.

## Manual setup for custom layouts

For a custom layout, use these steps instead of the automatic setup. From the repository root, copy the mod into the Herdr configuration folder.

```sh
home="${HERDR_APP_HOME:-$HOME/.config/herdr-app}"
target="$home/mods/arabic-pane"
mkdir "$target" && cp -R herdr/mods/arabic-pane/. "$target/" && herdr-app check "$target"
```

Use a personal copy of your layout. Keep the shipped layout intact. If your layout already uses the stock `pane` header, change its mod name to `arabic-pane`. The active tab block should include these settings under `content`. Keep your existing colors, borders and other styling.

```json
{
  "tab": "active",
  "pane": {
    "header": {
      "content": { "mod": "arabic-pane" },
      "position": "top",
      "reveal": "always",
      "height": 30
    },
    "lone": true
  }
}
```

Insert this zero-height block in the work column immediately after the terminal area and before the status bar. It marks the bottom of the pane area for pointer calculations.

```json
{
  "id": "arabic-hover-edge",
  "type": "block",
  "content": { "mod": "arabic-pane", "props": { "boundary": true } },
  "size": { "px": 0 }
}
```

Herdr reloads the layout when you save it. If the layout doesn't load, look for `layout.error` in the Herdr configuration folder. The tested layout uses 8 px of work-area padding, a 28 px status bar, a 1 px pane border and terminal padding of `[14, 12]`. If your layout differs, see the measurements in [hover.js](mods/arabic-pane/hover.js).

## Use

In an active Herdr terminal, pause the pointer over any Arabic word. Move the pointer away or click to dismiss the preview. It also expires after four seconds, even if the parent pane reloads.

Some programs put the letters into visual order before printing them. The mod scores both orders with local Arabic letter patterns. It keeps vowel marks attached to letters and preserves the order of digits. If a word reads backwards, move off it and hold **⌥ Option** while hovering again.

To disable the mod, restore the original header and remove the `arabic-hover-edge` block.

## Checks

Run from the repository root with Node.js, Swift, and Herdr installed. The tests were run with Node.js 26.15.

```sh
herdr-app check "$PWD/herdr/mods/arabic-pane"
node herdr/tests/arabic-pane/test-grid.mjs
node herdr/tests/arabic-pane/test-hover.mjs
node herdr/tests/arabic-pane/test-order.mjs
swift herdr/tests/arabic-pane/rtl-check.swift
```

The Node checks use synthetic rows. The mod checker loads the view without opening an interactive terminal. To check the live result, hover over Arabic beside English and numbers, then move away and confirm the popup closes.

The checked-in weights are ready to use. To regenerate them from the Arabic localizations installed on a Mac, run `python3 herdr/tests/arabic-pane/make-weights.py /tmp/arabic-weights.js` and compare the result with [weights.js](mods/arabic-pane/weights.js). System versions can produce different scores.

See [attribution](NOTICE.md) for the pane header and icons.
