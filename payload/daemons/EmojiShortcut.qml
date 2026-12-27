import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Services
import qs.services

Scope {
    Timer {
        id: request
        interval: 60
        repeat: true
        property var targetScreen: null
        property int tries: 0

        onTriggered: {
            const search = ShellState.componentsFor(targetScreen?.modelData)?.find("launcherSearch");
            if (search) {
                search.text = GlobalConfig.launcher.actionPrefix + "emoji ";
                search.forceActiveFocus();
                stop();
            } else if (++tries > 20) {
                stop();
            }
        }
    }

    InternalIpc.Handler {
        target: "emojiPicker"

        function open(): void {
            const screen = ShellState.forActive();
            if (!screen)
                return;
            screen.launcher = true;
            request.targetScreen = screen;
            request.tries = 0;
            request.restart();
        }
    }
}
