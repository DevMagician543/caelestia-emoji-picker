pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io

QtObject {
    id: root

    property bool active: true
    property string catalogPath: Qt.resolvedUrl("emoji-catalog.json").toString().replace("file://", "")
    property var entries: []
    property bool loading: true

    function matches(query: string, category: string): var {
        const words = query.split(/\s+/).filter(Boolean);
        const matches = entries.filter(entry => {
            if (category === "all" ? entry.group === "glyphs" : entry.group !== category)
                return false;
            return words.every(word => entry.glyph.includes(word)
                || entry.searchWords.some(part => part.startsWith(word))
                || (!/^[a-z0-9]/i.test(word) && entry.searchText.includes(word)));
        });
        if (!query)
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
