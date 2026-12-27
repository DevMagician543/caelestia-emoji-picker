import QtQuick

EmojiGrid {
    catalogModel: EmojiCatalog {
        catalogPath: Qt.resolvedUrl("../../assets/emoji-catalog.json").toString().replace("file://", "")
    }
}
