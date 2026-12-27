pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls

Item {
    id: root

    property SearchBar search: null
    property ScreenState screenState: null
    property bool compact: false
    required property var catalogModel
    property var categorySelector: null
    property string externalSelection: ""
    readonly property bool loading: catalogModel?.loading ?? true
    readonly property string glyphFont: {
        const body = Tokens.font.body.small.family;
        if (/nerd font|\bNF[MP]?\b/i.test(body))
            return body;
        const families = Qt.fontFamilies();
        return families.find(name => name === "Symbols Nerd Font Mono")
            ?? families.find(name => name === "Symbols Nerd Font")
            ?? families.find(name => /Nerd Font Mono$/i.test(name))
            ?? families.find(name => /Nerd Font$/i.test(name))
            ?? body;
    }

    implicitWidth: compact ? 410 : 680
    implicitHeight: 510

    property string category: "all"
    property var hoveredEntry: null

    readonly property var categories: [
        { id: "recent", name: qsTr("Recently used"), icon: "history" },
        { id: "all", name: qsTr("All emojis"), icon: "apps" },
        { id: "smileys", name: qsTr("Smileys & emotion"), icon: "sentiment_satisfied" },
        { id: "people", name: qsTr("People & body"), icon: "person" },
        { id: "nature", name: qsTr("Animals & nature"), icon: "pets" },
        { id: "food", name: qsTr("Food & drink"), icon: "restaurant" },
        { id: "travel", name: qsTr("Travel & places"), icon: "travel_explore" },
        { id: "activities", name: qsTr("Activities"), icon: "sports_soccer" },
        { id: "objects", name: qsTr("Objects"), icon: "lightbulb" },
        { id: "symbols", name: qsTr("Symbols"), icon: "tag" },
        { id: "flags", name: qsTr("Flags"), icon: "flag" },
        { id: "components", name: qsTr("Skin tones & hair"), icon: "palette" },
        { id: "glyphs", name: qsTr("Extra symbols & glyphs"), icon: "font_download" }
    ]
    property string query: (search?.text ?? "").slice(GlobalConfig.launcher.actionPrefix.length).replace(/^emojis?\s*/, "").trim().toLowerCase()
    readonly property var filtered: catalogModel ? catalogModel.matches(query, category) : []
    readonly property int count: filtered.length
    readonly property var currentItem: grid.currentItem
    readonly property var selected: filtered[grid.currentIndex] ?? null
    readonly property var detail: hoveredEntry ?? selected

    function selectCategory(id: string): void {
        if (categorySelector)
            categorySelector(id);
        else
            category = id;
        search?.forceActiveFocus();
    }

    function moveCategory(delta: int): void {
        const index = categories.findIndex(item => item.id === category);
        const next = (Math.max(0, index) + delta + categories.length) % categories.length;
        selectCategory(categories[next].id);
    }

    // The native plugin preview uses window shortcuts because the host owns its search field.
    Shortcut {
        sequence: "Tab"
        enabled: root.compact && root.visible && (root.screenState?.launcher ?? false)
        onActivated: root.moveCategory(1)
    }
    Shortcut {
        sequence: "Shift+Tab"
        enabled: root.compact && root.visible && (root.screenState?.launcher ?? false)
        onActivated: root.moveCategory(-1)
    }

    function moveSelection(delta: int): void {
        if (!count)
            return;
        grid.currentIndex = Math.max(0, Math.min(count - 1, grid.currentIndex + delta));
        grid.positionViewAtIndex(grid.currentIndex, GridView.Contain);
    }
    function incrementCurrentIndex(): void { moveSelection(1); }
    function decrementCurrentIndex(): void { moveSelection(-1); }
    function moveRows(delta: int): void { moveSelection(delta * grid.columns); }

    function activate(paste: bool): void {
        if (!selected)
            return;
        const glyph = selected.glyph;
        Quickshell.clipboardText = glyph;
        catalogModel.recordUsage(glyph);
        if (screenState)
            screenState.launcher = false;
        if (paste)
            Quickshell.execDetached(["sh", "-c", "sleep 0.25 && ydotool key 29:1 47:1 47:0 29:0"]);
    }

    function syncExternalSelection(): void {
        if (!externalSelection)
            return;
        const index = filtered.findIndex(entry => entry.glyph === externalSelection);
        if (index >= 0) {
            grid.currentIndex = index;
            grid.positionViewAtIndex(index, GridView.Contain);
        }
    }

    onExternalSelectionChanged: Qt.callLater(syncExternalSelection)
    onFilteredChanged: {
        hoveredEntry = null;
        if (!grid || !gridReveal)
            return;
        grid.currentIndex = count ? 0 : -1;
        grid.positionViewAtBeginning();
        if (externalSelection)
            Qt.callLater(syncExternalSelection);
        gridReveal.restart();
    }

    ParallelAnimation {
        id: gridReveal

        Anim {
            target: grid
            property: "opacity"
            from: 0.65
            to: 1
            type: Anim.DefaultEffects
        }
        Anim {
            target: grid
            property: "scale"
            from: 0.97
            to: 1
            type: Anim.DefaultSpatial
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.rightMargin: Tokens.padding.small
            spacing: Tokens.spacing.medium

            MaterialIcon {
                text: "emoji_emotions"
                color: Colours.palette.primary
                fontStyle: Tokens.font.icon.medium
            }
            StyledText {
                Layout.fillWidth: true
                text: qsTr("Emojis")
                font: Tokens.font.title.small
            }
            StyledText {
                text: qsTr("%1 results").arg(root.count)
                animate: true
                font: Tokens.font.label.small
                color: Colours.palette.onSurfaceVariant
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: root.compact ? 7 : root.categories.length
            columnSpacing: Tokens.spacing.extraSmall
            rowSpacing: Tokens.spacing.extraSmall

            Repeater {
                model: root.categories

                delegate: IconButton {
                    id: categoryButton

                    required property var modelData
                    Layout.fillWidth: true
                    icon: modelData.icon
                    checked: root.category === modelData.id
                    isRound: true
                    type: IconButton.Filled
                    inactiveColour: Colours.tPalette.surfaceContainer
                    inactiveOnColour: Colours.palette.onSurfaceVariant
                    activeColour: Colours.palette.primary
                    activeOnColour: Colours.palette.onPrimary
                    scale: pressed ? 0.92 : checked ? 1.035 : hovered ? 1.025 : 1

                    Behavior on scale {
                        Anim { type: Anim.FastSpatial }
                    }

                    onClicked: root.selectCategory(modelData.id)
                    Accessible.name: modelData.name

                    ToolTip {
                        id: categoryTip

                        parent: categoryButton
                        visible: categoryButton.hovered
                        delay: 400
                        text: categoryButton.modelData.name
                        x: (parent.width - width) / 2
                        y: -height - categoryButton.Tokens.spacing.small
                        leftPadding: categoryButton.Tokens.padding.medium
                        rightPadding: categoryButton.Tokens.padding.medium
                        topPadding: categoryButton.Tokens.padding.small
                        bottomPadding: categoryButton.Tokens.padding.small

                        background: StyledRect {
                            radius: categoryButton.Tokens.rounding.full
                            color: Colours.palette.secondaryContainer
                        }

                        contentItem: StyledText {
                            text: categoryTip.text
                            font: categoryButton.Tokens.font.label.medium
                            color: Colours.palette.onSecondaryContainer
                        }

                        enter: Transition {
                            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: categoryButton.Tokens.anim.durations.small; easing.type: Easing.OutCubic }
                        }
                        exit: Transition {
                            NumberAnimation { property: "opacity"; from: 1; to: 0; duration: categoryButton.Tokens.anim.durations.small; easing.type: Easing.InCubic }
                        }
                    }
                }
            }
        }

        StyledRect {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Tokens.rounding.extraLarge
            color: Colours.tPalette.surfaceContainer

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.small

                StyledText {
                    Layout.fillWidth: true
                    Layout.leftMargin: Tokens.padding.small
                    text: root.categories.find(item => item.id === root.category)?.name ?? ""
                    animate: true
                    color: Colours.palette.onSurfaceVariant
                    font: Tokens.font.label.medium
                }

                GridView {
                    id: grid

                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: columns * cellWidth
                    Layout.fillHeight: true
                    readonly property real availableWidth: parent.width
                    readonly property int columns: Math.max(1, Math.floor(availableWidth / (Tokens.sizes.launcher.itemHeight + Tokens.spacing.small)))
                    cellWidth: Math.max(1, Math.floor(availableWidth / columns))
                    cellHeight: cellWidth
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.filtered
                    reuseItems: true
                    cacheBuffer: cellHeight * 2
                    currentIndex: 0
                    highlightMoveDuration: Tokens.anim.durations.small
                    highlight: Item {
                        width: grid.cellWidth
                        height: grid.cellHeight

                        StyledRect {
                            anchors.fill: parent
                            anchors.margins: Math.max(2, Tokens.spacing.extraSmall / 2)
                            radius: Tokens.rounding.large
                            color: Colours.palette.primaryContainer
                        }
                    }

                    ScrollBar.vertical: StyledScrollBar { flickable: grid }

                    delegate: Item {
                        id: cell

                        required property var modelData
                        required property int index
                        width: grid.cellWidth
                        height: grid.cellHeight
                        clip: true
                        readonly property string glyph: modelData?.glyph ?? ""
                        readonly property int firstCodePoint: glyph.codePointAt(0) ?? 0
                        readonly property bool regionalIndicator: firstCodePoint >= 0x1f1e6 && firstCodePoint <= 0x1f1ff && glyph.length === 2
                        readonly property bool colorEmoji: modelData?.group !== "glyphs" || regionalIndicator
                        readonly property bool longSymbol: modelData?.group === "glyphs" && Array.from(glyph).length > 2

                        GridView.onPooled: {
                            if (root.hoveredEntry === modelData)
                                root.hoveredEntry = null;
                        }

                        GridView.onReused: {
                            if (tileState.containsMouse)
                                root.hoveredEntry = modelData;
                        }

                        StyledRect {
                            anchors.fill: parent
                            anchors.margins: Math.max(2, Tokens.spacing.extraSmall / 2)
                            radius: cell.GridView.isCurrentItem || tileState.pressed ? Tokens.rounding.large : Tokens.rounding.medium
                            color: cell.GridView.isCurrentItem ? "transparent" : Qt.alpha(Colours.palette.onSurface, 0.035)

                            Behavior on radius { Anim { type: Anim.FastSpatial } }

                            StateLayer {
                                id: tileState
                                color: cell.GridView.isCurrentItem ? Colours.palette.onPrimaryContainer : Colours.palette.onSurface
                                onContainsMouseChanged: {
                                    if (containsMouse)
                                        root.hoveredEntry = cell.modelData;
                                    else if (root.hoveredEntry === cell.modelData)
                                        root.hoveredEntry = null;
                                }
                                onClicked: {
                                    grid.currentIndex = cell.index;
                                    root.activate(false);
                                }
                            }

                            Text {
                                id: glyphLabel

                                // Rasterize color glyphs at their actual animated size. Scaling an
                                // already rasterized small glyph makes bitmap emoji look blurry.
                                property real emojiSizeFactor: tileState.pressed ? 0.88 : tileState.containsMouse ? 1.12 : cell.GridView.isCurrentItem ? 1.06 : 1

                                Behavior on emojiSizeFactor {
                                    enabled: cell.colorEmoji
                                    Anim { type: Anim.FastSpatial }
                                }

                                anchors.centerIn: parent
                                anchors.alignWhenCentered: cell.colorEmoji
                                width: Math.max(1, cell.colorEmoji || cell.longSymbol ? parent.width - 4 : (parent.width - Tokens.padding.extraSmall * 2) / 1.18)
                                height: Math.max(1, cell.colorEmoji ? parent.height - 4 : (parent.height - Tokens.padding.extraSmall * 2) / 1.18)
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: cell.glyph
                                textFormat: Text.PlainText
                                color: cell.GridView.isCurrentItem ? Colours.palette.onPrimaryContainer : Colours.palette.onSurface
                                font.family: cell.colorEmoji ? "Noto Color Emoji" : root.glyphFont
                                renderType: cell.colorEmoji ? Text.NativeRendering : Text.QtRendering
                                font.pixelSize: {
                                    const base = cell.colorEmoji && !cell.regionalIndicator ? Math.min(cell.width * 0.61, 40) : Math.min(cell.width * 0.53, 32);
                                    return cell.colorEmoji ? Math.max(7, Math.round(base * emojiSizeFactor)) : base;
                                }
                                fontSizeMode: Text.Fit
                                minimumPixelSize: 7
                                elide: Text.ElideRight
                                scale: cell.colorEmoji ? 1 : tileState.pressed ? 0.86 : cell.longSymbol ? 1 : tileState.containsMouse ? 1.18 : cell.GridView.isCurrentItem ? 1.09 : 1

                                Behavior on scale {
                                    Anim { type: Anim.FastSpatial }
                                }
                            }
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        visible: !root.loading && root.count === 0
                        spacing: Tokens.spacing.small

                        MaterialIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "search_off"
                            color: Colours.palette.onSurfaceVariant
                            fontStyle: Tokens.font.icon.extraLarge
                        }
                        StyledText {
                            text: root.category === "recent" && !root.query ? qsTr("No recently used emojis yet") : qsTr("No matching emojis")
                            color: Colours.palette.onSurfaceVariant
                            font: Tokens.font.body.small
                        }
                    }

                    LoadingIndicator {
                        anchors.centerIn: parent
                        visible: root.loading
                        animated: root.loading
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.rightMargin: Tokens.padding.small
            spacing: Tokens.spacing.medium

            StyledText {
                Layout.fillWidth: true
                text: root.detail?.name ?? ""
                animate: true
                elide: Text.ElideRight
                font: Tokens.font.body.small
            }
            StyledText {
                text: qsTr("↵ Copy  ·  Shift+↵ Paste")
                font: Tokens.font.label.small
                color: Colours.palette.onSurfaceVariant
            }
        }
    }
}
