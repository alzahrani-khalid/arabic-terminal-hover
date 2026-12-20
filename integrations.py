"""Opt-in configuration for Rex or Herdr. Run through install.sh."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent
CONFIG = Path.home() / ".config"


def create(path, data):
    """Publish a complete file without overwriting a racing edit."""
    with tempfile.NamedTemporaryFile(dir=path.parent) as tmp:
        tmp.write(data)
        tmp.flush()
        os.link(tmp.name, path)


def shortcut():
    folder = CONFIG / "rex"
    folder.mkdir(parents=True, exist_ok=True)
    module = folder / "arabic_preview.lua"
    init = folder / "init.lua"
    if init.is_symlink() or module.is_symlink():
        sys.exit("Rex configuration is symlinked. Use the manual shortcut instructions in README.md.")
    source = (ROOT / "rex" / module.name).read_bytes()
    if module.exists() and module.read_bytes() != source:
        sys.exit(f"Keeping the existing {module}. Compare it with rex/arabic_preview.lua first.")
    before = init.read_bytes() if init.exists() else b""
    existing = re.search(rb"""(?m)^\s*require\s*\(?\s*['"]arabic_preview['"]""", before)
    if not existing and re.search(rb"""(?mi)^\s*rex\.bind\s*\(\s*['"](?:alt\+cmd|cmd\+alt)\+a['"]""", before):
        sys.exit("The Option-Command-A shortcut is already bound in init.lua. No changes made.")
    if not existing and re.search(rb"(?m)^return\b", before):
        sys.exit("Add the shortcut manually before the final return in init.lua. See README.md.")
    if not module.exists():
        create(module, source)
    if not existing:
        line = b'require("arabic_preview")\n'
        if init.exists():
            with tempfile.NamedTemporaryFile(dir=folder, prefix="init.lua.before-hover-", delete=False) as backup:
                backup.write(before)
            print(f"Saved the original configuration in {backup.name}")
            with tempfile.TemporaryDirectory(dir=folder) as staging:
                updated = Path(staging) / init.name
                updated.write_bytes(before + (b"\n" if before and not before.endswith(b"\n") else b"") + line)
                shutil.copymode(init, updated)
                if init.read_bytes() != before:
                    sys.exit("Rex configuration changed during installation. Please retry.")
                updated.replace(init)
        else:
            create(init, line)
    print("Reload your Rex configuration. Press Option-Command-A for Arabic Preview.")


def nodes(root):
    yield root
    for child in root.get("children", []):
        yield from nodes(child)


def make_layout(root):
    # Work on the stock layout in memory. Never edit main.json or shared.json.
    panes = [node["content"] for node in nodes(root) if node.get("content", {}).get("tab") == "active"]
    work = next((node for node in nodes(root) if node.get("id") == "work"), {})
    children = work.get("children", [])
    body = next((i for i, child in enumerate(children) if child.get("id") == "work-body"), None)
    if len(panes) != 1 or body is None or work.get("type") != "column":
        sys.exit("Unrecognized Herdr layout. Follow the manual setup in herdr/README.md.")
    pane = panes[0].setdefault("pane", {})
    pane["lone"] = True
    header = pane.setdefault("header", {})
    header.update(content={"mod": "arabic-pane"}, position="top", reveal="always")
    header.setdefault("height", 30)
    # The sheet layout includes the 8px margin as a separate bottom row.
    after = body + 1
    if after < len(children) and children[after]["id"] == "work-bottom":
        after += 1
    children.insert(after, {"id": "arabic-hover-edge", "type": "block", "size": {"px": 0},
                            "content": {"mod": "arabic-pane", "props": {"boundary": True}}})
    return json.dumps(root, ensure_ascii=False, indent=2).encode() + b"\n"


def files(folder):
    # Herdr generates local type definitions and editor metadata. Ignore those.
    return {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in folder.iterdir()
            if p.is_file() and (p.suffix in (".js", ".svg") or p.name == "mod.json")}


def herdr():
    folder = Path(os.environ.get("HERDR_APP_HOME") or CONFIG / "herdr-app").expanduser().resolve()
    binary = shutil.which("herdr-app") or "/Applications/Herdr.app/Contents/MacOS/Herdr"
    layouts = folder / "layouts"
    stock = layouts / "main.json"
    layout = layouts / "arabic-hover.json"
    target = folder / "mods" / "arabic-pane"
    if not Path(binary).is_file() or not stock.is_file() or not target.parent.is_dir():
        sys.exit("Open Herdr desktop once first. Its herdr-app checker and main layout are required.")
    if layout.is_symlink() or target.is_symlink():
        sys.exit("Refusing to replace symlinked Herdr files.")
    if layout.exists():
        if not any(n.get("content", {}).get("mod") == "arabic-pane" for n in nodes(json.loads(layout.read_bytes()))):
            sys.exit(f"An unrelated layout already exists at {layout}. Keeping it unchanged.")
        new_layout = None
    else:
        new_layout = make_layout(json.loads(stock.read_bytes()))
    source = ROOT / "herdr" / "mods" / target.name
    manifest = files(source)
    receipt = ".arabic-hover-files.json"
    if target.exists() and files(target) != manifest:
        if not (target / receipt).is_file() or json.loads((target / receipt).read_bytes()) != files(target):
            sys.exit(f"Keeping the locally modified pane at {target}. Review it before updating.")
    with tempfile.TemporaryDirectory(dir=folder, prefix=".hover-install-") as tmp:
        staged = Path(tmp) / target.name
        staged.mkdir()
        for name in manifest:
            shutil.copyfile(source / name, staged / name)
        (staged / receipt).write_text(json.dumps(manifest, sort_keys=True))
        subprocess.run([binary, "check", str(staged)], check=True)
        if not target.exists():
            staged.rename(target)
        elif files(target) != manifest:
            backups = folder / "arabic-hover-backups"
            backups.mkdir(exist_ok=True)
            backup = Path(tempfile.mkdtemp(dir=backups)) / target.name
            target.rename(backup)
            try:
                staged.rename(target)
            except OSError:
                backup.rename(target)
                raise
            print(f"Saved the previous pane at {backup}")
        if new_layout:
            create(layout, new_layout)
    print("In Herdr, use Control-Shift-L to switch to the arabic-hover layout.")
    print("Your original layout is unchanged. Switch back at any time.")


if __name__ == "__main__":
    try:
        actions = {"--herdr": herdr, "--rex-shortcut": shortcut}
        if len(sys.argv) != 2 or sys.argv[1] not in actions:
            sys.exit("Use ./install.sh --herdr or ./install.sh --rex-shortcut")
        actions[sys.argv[1]]()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"Installation failed. {error}")
