pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Plugins
import qs.services
import devmagician543.emojipicker

QtObject {
    id: provider

    required property SettingsObject settings
    readonly property string action: (settings?.action ?? "emoji").trim() || "emoji"
    readonly property string actionDescription: qsTr("Browse and search the emoji grid")
    readonly property string actionIcon: "emoji_emotions"
    readonly property int limit: 250
    property string category: "all"

    readonly property var catalog: Hooks.value("devmagician543.emojipicker.catalog", null)

    readonly property Component preview: Component {
        EmojiGrid {
            property var result: null

            compact: true
            catalogModel: provider.catalog
            category: provider.category
            categorySelector: id => provider.category = id
            query: result?.query ?? ""
            externalSelection: result?.glyph ?? ""
            screenState: ShellState.forActive()
        }
    }

    function query(text: string): var {
        const needle = String(text ?? "").trim().toLowerCase();
        if (catalog && !catalog.active)
            Qt.callLater(catalog.ensureLoaded);
        const matches = catalog?.matches(needle, category) ?? [];
        if (!matches.length) {
            return [{
                name: (catalog?.loading ?? true) ? qsTr("Loading emojis…") : category === "recent" && !needle ? qsTr("No recently used emojis yet") : qsTr("No matching emojis"),
                icon: "emoji_emotions",
                query: needle,
                keepOpen: true
            }];
        }
        return matches.slice(0, limit).map(entry => ({
            name: entry.name,
            description: entry.glyph,
            icon: entry.glyph,
            glyph: entry.glyph,
            query: needle,
            activate: screenState => provider.copy(entry.glyph),
            actions: [{
                icon: "content_paste_go",
                shortcut: "Shift+Return",
                run: () => provider.paste(entry.glyph)
            }]
        }));
    }

    function copy(glyph: string): void {
        Quickshell.clipboardText = glyph;
        catalog.recordUsage(glyph);
    }

    function paste(glyph: string): void {
        copy(glyph);
        const screen = ShellState.forActive();
        if (screen)
            screen.launcher = false;
        Quickshell.execDetached(["sh", "-c", "sleep 0.25 && ydotool key 29:1 47:1 47:0 29:0"]);
    }
}
