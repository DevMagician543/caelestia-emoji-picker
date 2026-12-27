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

    // Build category and glyph indexes once per catalog load. The caches are scoped to
    // their indexes, so a catalog reload or a change to recents invalidates the right results.
    property var catalogIndex: ({ groups: ({ all: [] }), cache: new Map() })

    readonly property var recentIndex: {
        const glyphs = recentGlyphs;
        const entriesByGlyph = new Map();
        if (glyphs.length > 0) {
            const wanted = new Set(glyphs);
            for (const entry of entries) {
                if (wanted.has(entry.glyph))
                    entriesByGlyph.set(entry.glyph, entry);
                if (entriesByGlyph.size === wanted.size)
                    break;
            }
        }
        return { candidates: glyphs.map(glyph => entriesByGlyph.get(glyph)).filter(Boolean), cache: new Map() };
    }

    function ensureLoaded(): void {
        if (!active) {
            loading = true;
            active = true;
        }
    }

    function matches(query: string, category: string): var {
        const recent = category === "recent";
        const index = recent ? recentIndex : catalogIndex;
        const candidates = recent ? index.candidates : index.groups[category] ?? [];
        if (!query)
            return candidates;

        const cacheKey = category + "\n" + query;
        if (index.cache.has(cacheKey))
            return index.cache.get(cacheKey);

        const words = query.split(/\s+/).filter(Boolean);
        const matches = candidates.filter(entry => words.every(word => entry.glyph.includes(word)
            || entry.searchWords.some(part => part.startsWith(word))
            || (!/^[a-z0-9]/i.test(word) && entry.searchText.includes(word))));

        // The six relevance ranks are small, so bucket results in a single pass rather than
        // recomputing rank for both entries every time a comparison sort calls its comparator.
        let results = matches;
        if (!recent) {
            const buckets = [[], [], [], [], [], []];
            for (const entry of matches) {
                let rank = 5;
                if (entry.glyph === query || entry.nameLower === query)
                    rank = 0;
                else if (entry.nameLower.startsWith(query + " "))
                    rank = 1;
                else if (words.every(word => entry.nameWords.includes(word)))
                    rank = 2;
                else if (words.every(word => entry.nameWords.some(part => part.startsWith(word))))
                    rank = 3;
                else if (words.every(word => entry.searchWords.includes(word)))
                    rank = 4;
                buckets[rank].push(entry);
            }
            results = buckets[0].concat(buckets[1], buckets[2], buckets[3], buckets[4], buckets[5]);
        }
        // Bound memory use while making duplicate provider/preview queries and backspacing cheap.
        if (index.cache.size >= 24)
            index.cache.delete(index.cache.keys().next().value);
        index.cache.set(cacheKey, results);
        return results;
    }

    readonly property FileView reader: FileView {
        path: root.active ? root.catalogPath : ""
        printErrors: root.active
        onLoaded: {
            try {
                const entries = [];
                const groups = ({ all: [] });
                for (const raw of JSON.parse(text()).entries) {
                    const nameLower = raw.name.toLowerCase();
                    const searchText = `${raw.name} ${raw.keywords}`.toLowerCase();
                    const entry = {
                        glyph: raw.glyph,
                        name: raw.name,
                        nameLower: nameLower,
                        group: raw.group,
                        nameWords: nameLower.split(/[\s,:-]+/),
                        searchWords: searchText.split(/[\s,:-]+/),
                        searchText: `${raw.glyph} ${searchText}`.toLowerCase()
                    };
                    entries.push(entry);
                    if (!groups[entry.group])
                        groups[entry.group] = [];
                    groups[entry.group].push(entry);
                    if (entry.group !== "glyphs")
                        groups.all.push(entry);
                }
                root.entries = entries;
                root.catalogIndex = { groups: groups, cache: new Map() };
            } catch (error) {
                console.warn("Could not load emoji catalog:", error);
            }
            root.loading = false;
        }
        onLoadFailed: {
            if (root.active)
                root.loading = false;
        }
    }

}
