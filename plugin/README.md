# Emoji Picker

A categorized emoji grid in the Caelestia Plugins launcher. Type `>emoji ` and a search term, select a category, and click an emoji to copy it. The history category shows the last 50 unique selections across sessions. Use Tab and Shift+Tab to cycle categories, and the native result list for arrow-key navigation and the paste action for direct paste (requires ydotool).

Enable the plugin in Nexus → Plugins. You can change its launcher command in its settings if Launcher+ already provides `>emoji`.

To bind Super + Period, use `qs -c caelestia ipc call emojiPicker open` in your Hyprland config. The [repository installer](https://github.com/DevMagician543/caelestia-emoji-picker) can configure the shortcut automatically.

GPL-3.0-only. The bundled Unicode catalog includes its own license.
