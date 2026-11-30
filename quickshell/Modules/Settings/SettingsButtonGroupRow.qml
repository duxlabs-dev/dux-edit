import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

// One choice of a few short options.
SettingsRow {
    id: root

    property string text: ""
    property string description: ""
    property string currentValue: ""
    property var options: []
    property var optionValues: []

    signal valueChanged(string value)

    title: text
    subtitle: description
    forceStacked: width - buttonGroup.naturalWidth - paddingH * 2 - Style.spacingL < Style.spacingXL * 8

    DButtonGroup {
        id: buttonGroup

        size: "small"
        arrowKeysSelect: false
        model: root.options
        currentIndex: root.optionValues.indexOf(root.currentValue)
        enabled: root.enabled
        fillWidth: root.stacked
        width: root.stacked ? root.width - root.paddingH * 2 : implicitWidth
        Accessible.name: root.text
        onSelectionChanged: (index, selected) => {
            if (!selected || index === root.optionValues.indexOf(root.currentValue))
                return;
            root.valueChanged(root.optionValues[index]);
        }
    }
}
