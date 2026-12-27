#!/usr/bin/env python3
"""Install the Caelestia launcher emoji picker using targeted configuration edits."""

import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time

PACKAGE = Path(__file__).resolve().parent
PAYLOAD = PACKAGE / "payload"
PLUGIN = PACKAGE / "plugin"
PLUGIN_ID = "devmagician543/emojipicker"
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
STATE = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state"))
IPC_COMMAND = "qs -c caelestia ipc call emojiPicker open"


class InstallError(Exception):
    pass


def replace_once(text, old, new, description):
    if text.count(old) != 1:
        raise InstallError(f"Unsupported configuration: could not locate {description} exactly once.")
    return text.replace(old, new, 1)


def replace_regex(text, pattern, replacement, description):
    result, count = re.subn(pattern, replacement, text, flags=re.MULTILINE)
    if count != 1:
        raise InstallError(f"Unsupported configuration: could not locate {description} exactly once.")
    return result


def patch_content_list(text):
    if "readonly property bool showEmojis:" in text:
        if 'id: emojiPicker' not in text or 'name: "emoji"' not in text or 'sourceComponent: EmojiPicker' not in text:
            raise InstallError("ContentList.qml contains an incomplete emoji integration.")
        return text
    text = replace_regex(text, r'^(    readonly property bool showWallpapers: [^\n]+)$',
        r'\1\n    readonly property bool showEmojis: ["emoji", "emojis"].some(action => search.text === GlobalConfig.launcher.actionPrefix + action || search.text.startsWith(GlobalConfig.launcher.actionPrefix + action + " "))',
        "wallpaper mode in ContentList.qml")
    text = replace_once(text, "readonly property var currentList: ",
        "readonly property var currentList: showEmojis ? emojiPicker.item : ", "active launcher list")
    text = replace_once(text, "property string animState: ",
        'property string animState: showEmojis ? "emoji" : ', "launcher animation state")
    text = replace_once(text, '        State {\n            name: "wallpapers"', '''        State {
            name: "emoji"
            PropertyChanges {
                root.implicitWidth: 680
                root.implicitHeight: Math.min(root.maxHeight, 510)
                emojiPicker.active: true
            }
        },
        State {
            name: "wallpapers"''', "wallpaper state")
    text = replace_once(text, '    Loader {\n        id: wallpaperList', '''    Loader {
        id: emojiPicker
        active: false
        anchors.fill: parent
        sourceComponent: EmojiPicker {
            search: root.search
            screenState: root.screenState
        }
    }
    Loader {
        id: wallpaperList''', "wallpaper loader")
    text = replace_regex(text, r'^(        opacity: )(.*root\.currentList\?\.count === 0.*)$',
        r'\1!root.showEmojis && \2', "empty-results banner")
    return text


def patch_content(text):
    if "list.showEmojis" in text:
        if not all(fragment in text for fragment in ("moveRows(-1)", "moveRows(1)", "list.currentList?.activate(true)", "Qt.Key_Backtab")):
            raise InstallError("Content.qml contains an incomplete emoji integration.")
        if "list.currentList?.moveCategory(1)" in text and "list.currentList?.moveCategory(-1)" in text:
            return text
        return replace_once(text, '''            if (list.showEmojis && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
                if (event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier))
                    list.currentList?.decrementCurrentIndex();
                else
                    list.currentList?.incrementCurrentIndex();
                event.accepted = true;
                return;
            }
''', '''            if (list.showEmojis && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
                if (event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier))
                    list.currentList?.moveCategory(-1);
                else
                    list.currentList?.moveCategory(1);
                event.accepted = true;
                return;
            }
''', "emoji category key handler")
    text = replace_once(text, "        onAccepted: {\n", '''        onAccepted: {
            if (list.showEmojis) {
                list.currentList?.activate(false);
                return;
            }
''', "launcher enter handler")
    text = replace_once(text, '''        Keys.onUpPressed: list.currentList?.decrementCurrentIndex()
        Keys.onDownPressed: list.currentList?.incrementCurrentIndex()''', '''        Keys.onUpPressed: list.showEmojis ? list.currentList?.moveRows(-1) : list.currentList?.decrementCurrentIndex()
        Keys.onDownPressed: list.showEmojis ? list.currentList?.moveRows(1) : list.currentList?.incrementCurrentIndex()
        Keys.onLeftPressed: event => {
            if (list.showEmojis && event.modifiers === Qt.NoModifier) {
                list.currentList?.decrementCurrentIndex();
                event.accepted = true;
            } else {
                event.accepted = false;
            }
        }
        Keys.onRightPressed: event => {
            if (list.showEmojis && event.modifiers === Qt.NoModifier) {
                list.currentList?.incrementCurrentIndex();
                event.accepted = true;
            } else {
                event.accepted = false;
            }
        }''', "launcher arrow keys")
    text = replace_once(text, "        Keys.onPressed: event => {\n", '''        Keys.onPressed: event => {
            if (list.showEmojis && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ShiftModifier)) {
                list.currentList?.activate(true);
                event.accepted = true;
                return;
            }
            if (list.showEmojis && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
                if (event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier))
                    list.currentList?.moveCategory(-1);
                else
                    list.currentList?.moveCategory(1);
                event.accepted = true;
                return;
            }
''', "launcher key handler")
    return text


def patch_actions(text):
    if re.search(r'command:\s*\[\s*"autocomplete",\s*"emoji"\s*\]', text):
        return text
    pattern = r'^(            )(return |const actions = )(GlobalConfig\.launcher\.actions\.values\.filter\([^\n]+\);)$'

    def add_action(match):
        indent, declaration, expression = match.groups()
        result = indent + "const actions = " + expression + "\n"
        result += indent + 'if (!actions.some(a => a.command?.[0] === "autocomplete" && a.command?.[1] === "emoji"))\n'
        result += indent + '    actions.push({name: qsTr("Emojis"), description: qsTr("Search and copy emojis"), icon: "emoji_emotions", command: ["autocomplete", "emoji"], enabled: true, dangerous: false});'
        if declaration == "return ":
            result += "\n" + indent + "return actions;"
        return result

    return replace_regex(text, pattern, add_action, "launcher actions model")


def patch_shell(text):
    if re.search(r'^\s*EmojiShortcut\s*\{\s*\}', text, re.MULTILINE):
        return text
    return replace_once(text, "    Shortcuts {}\n", "    Shortcuts {}\n    EmojiShortcut {}\n", "shell shortcut initialization")


def prepare_keybind(hypr_dir):
    lua = hypr_dir / "hyprland/keybinds.lua"
    if lua.is_file():
        original = lua.read_text()
        pattern = r'^(\s*create_bind\(vars\.kbEmoji\s*,\s*hl\.dsp\.exec_cmd\(")([^"\n]+)("\)\)[^\n]*)$'
        return lua, replace_regex(original, pattern, lambda m: m[1] + IPC_COMMAND + m[3], "Caelestia Lua emoji keybind")

    # Older Hyprland text configs commonly use a bind/bindr line for Period.
    candidates = [hypr_dir / "hyprland/keybinds.conf", hypr_dir / "keybinds.conf", hypr_dir / "hyprland.conf"]
    pattern = r'^(\s*bind[a-z]*\s*=\s*[^,\n]+,\s*(?:Period|period|\.)\s*,\s*exec\s*,\s*)([^\n]*caelestia (?:emoji|shell ipc emojiPicker)[^\n]*)$'
    for candidate in candidates:
        if candidate.is_file():
            original = candidate.read_text()
            if re.search(pattern, original, re.MULTILINE):
                return candidate, replace_regex(original, pattern, lambda m: m[1] + IPC_COMMAND, "legacy Hyprland emoji keybind")
    raise InstallError("Could not find Caelestia's emoji keybind. Use --skip-keybind to install the launcher action, then bind Super + Period to: " + IPC_COMMAND)


def find_system_shell():
    for system_config in os.environ.get("XDG_CONFIG_DIRS", "/etc/xdg").split(os.pathsep):
        candidate = Path(system_config) / "quickshell/caelestia"
        if (candidate / "shell.qml").is_file():
            return candidate
    raise InstallError("Could not find an installed Caelestia shell. Install Caelestia first.")


def prepare_changes(source, destination, hypr_dir, skip_keybind):
    changes = []
    patches = {
        "shell.qml": patch_shell,
        "modules/launcher/Content.qml": patch_content,
        "modules/launcher/ContentList.qml": patch_content_list,
        "modules/launcher/services/Actions.qml": patch_actions,
    }
    for relative, patch in patches.items():
        original = (source / relative).read_bytes()
        updated = patch(original.decode()).encode()
        if updated != original:
            changes.append((destination / relative, updated))
    files = {
        "modules/launcher/EmojiPicker.qml": PAYLOAD / "modules/launcher/EmojiPicker.qml",
        "modules/launcher/EmojiGrid.qml": PLUGIN / "EmojiGrid.qml",
        "modules/launcher/EmojiCatalog.qml": PLUGIN / "EmojiCatalog.qml",
        "modules/launcher/EmojiCatalogStore.qml": PAYLOAD / "modules/launcher/EmojiCatalogStore.qml",
        "assets/emoji-catalog.json": PLUGIN / "emoji-catalog.json",
        "daemons/EmojiShortcut.qml": PAYLOAD / "daemons/EmojiShortcut.qml",
    }
    for relative, payload_file in files.items():
        data = payload_file.read_bytes()
        original = source / relative
        if not original.is_file() or original.read_bytes() != data:
            changes.append((destination / relative, data))
    if not skip_keybind:
        keybind, contents = prepare_keybind(hypr_dir)
        if keybind.read_bytes() != contents.encode():
            changes.append((keybind, contents.encode()))
    return changes


def prepare_plugin_changes(plugin_dir, plugins_config, hypr_dir, skip_keybind):
    changes = []
    for file in sorted(PLUGIN.iterdir()):
        if not file.is_file():
            continue
        target = plugin_dir / file.name
        data = file.read_bytes()
        if not target.is_file() or target.read_bytes() != data:
            changes.append((target, data))

    original = plugins_config.read_bytes() if plugins_config.is_file() else b"{}"
    config = json.loads(original)
    if not isinstance(config, dict):
        raise InstallError("plugins.json must contain a JSON object.")
    enabled = config.setdefault("enabled", [])
    if not isinstance(enabled, list):
        raise InstallError("plugins.json enabled must be a list.")
    if PLUGIN_ID not in enabled:
        enabled.append(PLUGIN_ID)
        changes.append((plugins_config, (json.dumps(config, indent=4) + "\n").encode()))
    if not skip_keybind:
        keybind, contents = prepare_keybind(hypr_dir)
        if keybind.read_bytes() != contents.encode():
            changes.append((keybind, contents.encode()))
    return changes


def digest(data):
    return hashlib.sha256(data).hexdigest()


def atomic_write(path, data, mode):
    path.parent.mkdir(parents=True, exist_ok=True)
    descriptor, temporary = tempfile.mkstemp(prefix=".emoji-install-", dir=path.parent)
    try:
        with os.fdopen(descriptor, "wb") as stream:
            stream.write(data)
        os.chmod(temporary, mode)
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def create_backup(changes, backup_root):
    backup_root.mkdir(parents=True, exist_ok=True)
    timestamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S-")
    backup = Path(tempfile.mkdtemp(prefix=timestamp, dir=backup_root))
    records = []
    for index, (path, data) in enumerate(changes):
        path = path.resolve()
        original = path.read_bytes() if path.exists() else None
        original_mode = stat.S_IMODE(path.stat().st_mode) if original is not None else 0o644
        filename = f"{index:02d}-{path.name}" if original is not None else None
        if filename is not None:
            (backup / filename).write_bytes(original)
        records.append({"path": str(path), "backup": filename, "mode": original_mode, "installed_sha256": digest(data)})
    (backup / "manifest.json").write_text(json.dumps(records, indent=2) + "\n")
    return backup, records


def restore_records(backup, records):
    for record in reversed(records):
        path = Path(record["path"])
        if record["backup"] is None:
            path.unlink(missing_ok=True)
        else:
            atomic_write(path, (backup / record["backup"]).read_bytes(), record["mode"])


def reload_desktop(no_reload, verify_picker):
    if no_reload or not os.environ.get("WAYLAND_DISPLAY"):
        print("Reload manually inside your session: caelestia shell restart -d && hyprctl reload")
        return
    if not all(shutil.which(command) for command in ("caelestia", "qs", "hyprctl")):
        print("Desktop commands unavailable. Reload Caelestia and Hyprland manually.")
        return
    subprocess.run(["caelestia", "shell", "restart", "-d"], check=True, timeout=30)
    if verify_picker:
        for attempt in range(12):
            ipc = subprocess.run(["qs", "-c", "caelestia", "ipc", "show"], capture_output=True, text=True, timeout=5)
            if ipc.returncode == 0 and "target emojiPicker" in ipc.stdout:
                break
            time.sleep(0.35)
        else:
            raise InstallError("Caelestia did not register the new emoji picker IPC endpoint.")
    subprocess.run(["hyprctl", "reload"], check=True, timeout=15)


def install(args):
    destination = args.shell_dir.expanduser().resolve()
    hypr_dir = args.hypr_dir.expanduser().resolve()
    create_override = not destination.exists()
    if create_override:
        source = find_system_shell()
    elif (destination / "shell.qml").is_file():
        source = destination
    else:
        raise InstallError(f"The shell directory exists but has no shell.qml: {destination}")

    supports_plugins = (source / "modules/launcher/LauncherProviders.qml").is_file()
    plugin_mode = args.mode == "plugin" or (args.mode == "auto" and supports_plugins)
    if plugin_mode and not supports_plugins:
        raise InstallError("This shell does not expose the Caelestia Plugins launcher-provider API. Use --mode standalone.")
    # Perform every compatibility check before copying or changing a file.
    if plugin_mode:
        if "readonly property bool showEmojis:" in (source / "modules/launcher/ContentList.qml").read_text():
            raise InstallError("Remove the standalone emoji integration before enabling the native plugin on this shell.")
        create_override = False
        plugin_dir = args.plugin_dir.expanduser().resolve()
        changes = prepare_plugin_changes(plugin_dir, args.plugins_config.expanduser().resolve(), hypr_dir, args.skip_keybind)
        print(f"Caelestia Plugins mode: {plugin_dir}")
    else:
        changes = prepare_changes(source, destination, hypr_dir, args.skip_keybind)
        print(f"Standalone Caelestia mode: {destination}")
        if create_override:
            print(f"Will create a user-local copy of the installed shell from {source}.")
    for path, _ in changes:
        print(f"  {'Patch' if path.exists() else 'Install'} {path}")
    if not changes:
        print("Emoji picker is already installed.")
        return
    if args.dry_run:
        print("Dry run complete. No configuration files changed.")
        return

    if create_override:
        destination.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix=".emoji-shell-", dir=destination.parent) as temp:
            staged = Path(temp) / "caelestia"
            shutil.copytree(source, staged, symlinks=True)
            os.replace(staged, destination)
    # Resolve links so existing user-owned dotfile symlinks remain intact.
    changes = [(path.resolve(), data) for path, data in changes]
    try:
        for path, _ in changes:
            if path.exists() and not os.access(path, os.W_OK):
                raise InstallError(f"File is not writable by the current user: {path}")
        backup, records = create_backup(changes, args.backup_root.expanduser())
    except Exception:
        if create_override:
            shutil.rmtree(destination)
        raise
    print(f"Backup: {backup}")

    completed = []
    reload_attempted = False
    try:
        for (path, data), record in zip(changes, records):
            atomic_write(path, data, record["mode"])
            completed.append(record)
        reload_attempted = True
        reload_desktop(args.no_reload, verify_picker=True)
    except Exception:
        restore_records(backup, completed)
        if create_override:
            shutil.rmtree(destination)
        if reload_attempted and not args.no_reload:
            try:
                reload_desktop(False, verify_picker=False)
            except Exception as error:
                print(f"Files restored, but the desktop reload failed: {error}", file=sys.stderr)
        print("Installation rolled back.", file=sys.stderr)
        raise
    print("Installed. Open >emoji in the launcher or use the configured emoji shortcut.")
    print(f"Restore with: bash install.sh --restore '{backup}'")
    if not shutil.which("ydotool"):
        print("Optional: install ydotool and run its user daemon to enable Shift+Enter direct paste.")


def restore(args):
    backup = args.restore.expanduser().resolve()
    records = json.loads((backup / "manifest.json").read_text())
    for record in records:
        path = Path(record["path"])
        if not path.is_file() or digest(path.read_bytes()) != record["installed_sha256"]:
            raise InstallError(f"File changed since installation: {path}. Restore the backup manually to avoid overwriting newer edits.")
    if args.dry_run:
        for record in records:
            print("Restore " + record["path"])
        return
    restore_records(backup, records)
    reload_desktop(args.no_reload, verify_picker=False)
    print("Original files restored.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=("auto", "plugin", "standalone"), default="auto", help="Auto-detect Caelestia Plugins or install the standalone launcher integration")
    parser.add_argument("--plugin-dir", type=Path, default=CONFIG / "caelestia/plugins/devmagician543-emojipicker", help="Native plugin installation directory")
    parser.add_argument("--plugins-config", type=Path, default=CONFIG / "caelestia/plugins.json", help="Native plugin enablement configuration")
    parser.add_argument("--dry-run", action="store_true", help="Check compatibility and show planned changes without writing files")
    parser.add_argument("--no-reload", action="store_true", help="Do not restart Caelestia or reload Hyprland")
    parser.add_argument("--skip-keybind", action="store_true", help="Install the launcher mode without changing the existing emoji shortcut")
    parser.add_argument("--shell-dir", type=Path, default=CONFIG / "quickshell/caelestia", help="Caelestia configuration directory")
    parser.add_argument("--hypr-dir", type=Path, default=CONFIG / "hypr", help="Hyprland configuration directory")
    parser.add_argument("--backup-root", type=Path, default=STATE / "caelestia-emoji-picker/backups", help="Directory for timestamped backups")
    parser.add_argument("--restore", type=Path, metavar="BACKUP", help="Restore files from a previous installation backup")
    args = parser.parse_args()
    try:
        if args.restore:
            restore(args)
        else:
            install(args)
    except (InstallError, OSError, UnicodeError, subprocess.SubprocessError, ValueError) as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
