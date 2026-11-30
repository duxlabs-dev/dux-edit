import QtQuick
import qs.Common
import qs.DCommon.Common

SettingsToggleRow {
    text: I18n.tr("%1 keys", "toggle label for vim style navigation, %1 is Vim").arg("Vim")
    checked: SettingsData.vimKeys
    onToggled: checked => SettingsData.vimKeys = checked
}
