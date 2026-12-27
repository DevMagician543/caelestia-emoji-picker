pragma Singleton

import QtQuick
import Quickshell

Singleton {
    readonly property EmojiCatalog catalog: EmojiCatalog {
        catalogPath: Qt.resolvedUrl("../../assets/emoji-catalog.json").toString().replace("file://", "")
    }
}
