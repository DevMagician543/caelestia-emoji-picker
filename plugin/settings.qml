import Caelestia.Plugins

SettingsObject {
    property string action: "emoji"

    SettingMeta on action {
        label: "Launcher command"
        description: "The command after the launcher prefix. Change it if another plugin already uses emoji."
        icon: "emoji_emotions"
        inputType: SettingMeta.TextField
    }
}
