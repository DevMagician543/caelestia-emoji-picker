pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    property bool active: true
    property string catalogPath: Qt.resolvedUrl("emoji-catalog.json").toString().replace("file://", "")
    property var entries: []
    property bool loading: true
    property var recentGlyphs: []
    property string recentPath: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/caelestia/emoji-picker-recents.json`
    readonly property int recentLimit: 50

    function parseRecents(raw: string): var {
        try {
            const parsed = JSON.parse(raw);
            if (Array.isArray(parsed))
                return Array.from(new Set(parsed.filter(glyph => typeof glyph === "string" && glyph.length > 0))).slice(0, recentLimit);
        } catch (error) {
            // A missing or malformed history starts empty.
        }
        return [];
    }

    function updateRecents(glyphs: var): void {
        if (JSON.stringify(recentGlyphs) !== JSON.stringify(glyphs))
            recentGlyphs = glyphs;
    }

    function recordUsage(glyph: string): void {
        if (!glyph)
            return;
        // Refresh from disk before writing so other launchers' selections are retained.
        history.reload();
        const existing = parseRecents(history.text());
        const updated = [glyph, ...existing.filter(item => item !== glyph)].slice(0, recentLimit);
        updateRecents(updated);
        history.setText(JSON.stringify(updated));
    }

    readonly property FileView history: FileView {
        path: root.recentPath
        blockLoading: true
        blockAllReads: true
        blockWrites: true
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.updateRecents(root.parseRecents(text()))
        onLoadFailed: root.updateRecents([])
        onSaveFailed: error => console.warn("Could not save recent emojis:", error)
    }

    function matches(query: string, category: string): var {
        const words = query.split(/\s+/).filter(Boolean);
        let candidates = entries;
        if (category === "recent") {
            const byGlyph = new Map(entries.map(entry => [entry.glyph, entry]));
            candidates = recentGlyphs.map(glyph => byGlyph.get(glyph)).filter(Boolean);
        }
        const matches = candidates.filter(entry => {
            if (category !== "recent" && (category === "all" ? entry.group === "glyphs" : entry.group !== category))
                return false;
            return words.every(word => entry.glyph.includes(word)
                || entry.searchWords.some(part => part.startsWith(word))
                || (!/^[a-z0-9]/i.test(word) && entry.searchText.includes(word)));
        });
        if (!query || category === "recent")
            return matches;

        // Show exact names and individual word matches before broad keyword matches.
        const rank = entry => {
            const name = entry.name.toLowerCase();
            if (entry.glyph === query || name === query)
                return 0;
            if (name.startsWith(query + " "))
                return 1;
            if (words.every(word => entry.nameWords.includes(word)))
                return 2;
            if (words.every(word => entry.nameWords.some(part => part.startsWith(word))))
                return 3;
            if (words.every(word => entry.searchWords.includes(word)))
                return 4;
            return 5;
        };
        return matches.sort((a, b) => rank(a) - rank(b));
    }

    readonly property FileView reader: FileView {
        path: root.active ? root.catalogPath : ""
        printErrors: root.active
        onLoaded: {
            try {
                root.entries = JSON.parse(text()).entries.map(entry => ({
                    glyph: entry.glyph,
                    name: entry.name,
                    group: entry.group,
                    nameWords: entry.name.toLowerCase().split(/[\s,:-]+/),
                    searchWords: `${entry.name} ${entry.keywords}`.toLowerCase().split(/[\s,:-]+/),
                    searchText: `${entry.glyph} ${entry.name} ${entry.keywords}`.toLowerCase()
                }));
            } catch (error) {
                console.warn("Could not load emoji catalog:", error);
            }
            root.loading = false;
        }
        onLoadFailed: root.loading = false
    }

}
