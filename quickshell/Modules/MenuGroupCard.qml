pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common

Item {
    id: card

    required property MenuGroup group

    readonly property bool translucent: Style.floatingWindowTransparency < 1
    readonly property real topRadius: group.topRadius
    readonly property real bottomRadius: group.bottomRadius

    visible: group.visible
    y: group.y + group.gap
    width: group.width
    height: group.height - group.gap

    ElevationShadow {
        anchors.fill: parent
        level: Style.elevationLevel2
        fallbackOffset: Style.spacingXS
        targetColor: card.translucent ? Style.floatingWindowSurface : Style.cardSurface
        borderColor: Style.outlineMedium
        borderWidth: Style.layerOutlineWidth
        shadowEnabled: Style.elevationEnabled && Style.popoutElevationEnabled
        topLeftRadius: card.topRadius
        topRightRadius: card.topRadius
        bottomLeftRadius: card.bottomRadius
        bottomRightRadius: card.bottomRadius
    }
}
