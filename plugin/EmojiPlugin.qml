pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Plugins
import Caelestia.Services
import qs.services
import devmagician543.emojipicker

Scope {
    id: root

    required property SettingsObject settings
    readonly property string action: (settings?.action ?? "emoji").trim() || "emoji"
    readonly property string owner: "devmagician543/emojipicker"
    readonly property EmojiCatalog catalog: EmojiCatalog { active: false }

    function open(): void {
        const screen = ShellState.forActive();
        if (!screen || ShellState.sessionLocked)
            return;
        catalog.ensureLoaded();
        // Handle both a closed launcher and a launcher already open on another action.
        ShellState.launcherInitialSearch = `${GlobalConfig.launcher.actionPrefix}${action} `;
        screen.launcher = true;
        request.targetScreen = screen;
        request.tries = 0;
        request.restart();
    }

    Timer {
        id: request
        interval: 60
        repeat: true
        property var targetScreen: null
        property int tries: 0

        onTriggered: {
            const search = ShellState.componentsFor(targetScreen?.modelData)?.find("launcherSearch");
            if (search) {
                search.text = `${GlobalConfig.launcher.actionPrefix}${root.action} `;
                ShellState.launcherInitialSearch = "";
                search.forceActiveFocus();
                stop();
            } else if (++tries > 20) {
                ShellState.launcherInitialSearch = "";
                stop();
            }
        }
    }

    InternalIpc.Handler {
        target: "emojiPicker"
        function open(): void { root.open(); }
    }

    onActionChanged: Hooks.setValue("launcher.action.emoji", root.owner, root.action)
    Component.onCompleted: {
        Hooks.setValue("launcher.action.emoji", root.owner, root.action);
        Hooks.setValue("devmagician543.emojipicker.catalog", root.owner, root.catalog);
    }

    function onUnload(): void {
        Hooks.clearValue("launcher.action.emoji", "devmagician543/emojipicker");
        Hooks.clearValue("devmagician543.emojipicker.catalog", "devmagician543/emojipicker");
    }
}
