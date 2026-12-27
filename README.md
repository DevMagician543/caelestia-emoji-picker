# Caelestia Emoji Picker

A native, theme-aware emoji grid for the Caelestia launcher. Browse 3,972 Unicode emoji entries, including skin-tone variants, and more than 10,000 additional glyphs from the Caelestia emoji catalog. Search by name or keywords, filter by category, and copy or paste a selection. The history icon opens the last 50 unique emoji or glyph selections, newest first. Recents are saved locally between sessions.

Works with both [Caelestia Plugins](https://github.com/deeadly137/caelestia-plugins) and [stock Caelestia](https://github.com/caelestia-dots/shell).

## Install

```bash
git clone https://github.com/DevMagician543/caelestia-emoji-picker.git
cd caelestia-emoji-picker
bash install.sh --dry-run
bash install.sh
```

The installer detects the launcher-provider API and chooses the native plugin when it is available. It uses the standalone integration on stock Caelestia. You can explicitly specify `--mode plugin` or `--mode standalone`.

Requirements are Python 3, Caelestia, Quickshell and Hyprland. Noto Color Emoji is recommended for color emoji rendering. A Nerd Font provides the extra icon glyphs even when your configured body font is different. Direct paste uses `ydotool` with its input daemon running. The emoji catalog is bundled and works offline.

## Caelestia Plugins

The API 1 plugin resides in [`plugin/`](plugin/). It is a `launcher-provider` with a preview component and a `custom` entry point for the launcher shortcut. The grid appears beside the launcher's native result list. The first 250 matching results are shown in the list for keyboard selection, while the grid contains all matches and can be scrolled independently.

The installer places the plugin in `~/.config/caelestia/plugins/devmagician543-emojipicker`, enables `devmagician543/emojipicker` in `plugins.json`, and updates the existing Hyprland emoji keybind. It uses the plugin runtime without patching the shell's QML.

For a manual plugin installation, copy the `plugin/` directory into `~/.config/caelestia/plugins/` as `devmagician543-emojipicker` and enable **Emoji Picker** in Nexus → Plugins. The plugin can also be loaded through `CAELESTIA_PLUGIN_PATH` pointing at this repository. For the plugin index, the entry is:

```json
{
  "id": "devmagician543/emojipicker",
  "repo": "https://github.com/DevMagician543/caelestia-emoji-picker.git",
  "path": "plugin"
}
```

If Launcher+ is also installed, both plugins use `>emoji` by default. Change either one's launcher command in its Nexus settings, for example to `emojigrid`, to give each provider its own command. The direct shortcut always opens this plugin's configured command.

## Stock Caelestia

The standalone installer adds the shared grid, catalog and shortcut handler to your user-local shell. It registers `>emoji` and `>emojis` as dedicated launcher modes with the full-width emoji grid. The integration targets the Caelestia 2.6 launcher layout and checks the expected code anchors before writing. If the shell is installed system-wide, the installer creates a user-local copy for customization.

## Controls

| Shortcut | Action |
| --- | --- |
| `Super + .` | Open the emoji picker (existing Caelestia emoji keybind) |
| `>emoji ` | Open from the launcher and search by typing a name |
| Click category / Tab / Shift+Tab | Filter the grid or cycle categories |
| Click emoji or Enter | Copy to clipboard |
| Shift+Enter | Copy and paste (standalone; plugin uses the paste row action/Shift+Return) |
| Arrow keys | Navigate the grid (standalone) or native results list (plugin) |

You can also open either installation with the same IPC command:

```sh
qs -c caelestia ipc call emojiPicker open
```

For custom Hyprland bindings, bind Super + Period to that command. The installer uses your existing `kbEmoji` binding, which defaults to Super + Period. Use `--skip-keybind` if you manage your shortcut separately.

## Installer details

On stock Caelestia, the installer makes targeted changes to `shell.qml`, launcher `Content.qml`, `ContentList.qml` and `services/Actions.qml`, and installs `EmojiPicker.qml`, `EmojiGrid.qml`, `EmojiCatalog.qml`, `EmojiCatalogStore.qml`, `EmojiShortcut.qml` and the catalog.

On Caelestia Plugins, it copies the manifest and plugin files and enables the plugin in `plugins.json`. In both modes it updates the existing emoji keybind, unless skipped. Every changed file is backed up in `~/.local/state/caelestia-emoji-picker/backups/`. Installation errors trigger a rollback. A successful live installation restarts Caelestia, checks the IPC endpoint and reloads Hyprland.

```sh
bash install.sh --no-reload      # apply files without restarting the shell
bash install.sh --skip-keybind   # keep your existing shortcut
bash install.sh --help
```

If installing to a test or custom config, use `--shell-dir`, `--hypr-dir`, `--plugin-dir` and `--plugins-config` as needed, with `--no-reload`.

### Restore

The installer prints its backup path. Use that path to restore:

```sh
bash install.sh --restore ~/.local/state/caelestia-emoji-picker/backups/TIMESTAMP
```

Restore checks the installed file hashes to protect edits made after installation. A local shell copy created from the system shell is retained with its original files restored.

## Source and licenses

`plugin/EmojiGrid.qml` and `plugin/EmojiCatalog.qml` are shared by both installations. The picker uses Caelestia's native QML components, theme palette and animation tokens. The catalog is loaded on first use and retained for the shell session. Category indexes and a bounded query cache avoid repeated catalog parsing and search ranking. Licensed under GPL-3.0-only; see [LICENSE](LICENSE).

Unicode emoji data derives from [Unicode Emoji Test Data](https://www.unicode.org/Public/emoji/latest/emoji-test.txt), version 18.0. Its license is embedded in `plugin/emoji-catalog.json`. Extra glyphs and keyword aliases come from the Caelestia CLI emoji catalog.
