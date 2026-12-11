import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.DCommon.Settings

SettingsToggleRow {
    text: I18n.tr("%1 keys", "toggle label for vim style navigation, %1 is Vim").arg("Vim")
    settingKey: "vimKeys"
    checked: SettingsData.vimKeys
    onToggled: checked => SettingsData.vimKeys = checked
}
