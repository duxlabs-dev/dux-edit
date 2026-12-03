import QtQuick
import qs.DCommon.Common

ElevationShadow {
    required property MenuGroup group

    visible: group.visible
    y: group.y + group.gap
    width: group.width
    height: group.height - group.gap
    level: Style.elevationLevel2
    fallbackOffset: Style.spacingXS
    targetColor: Style.cardSurface
    borderColor: Style.outlineMedium
    borderWidth: Style.layerOutlineWidth
    shadowEnabled: Style.elevationEnabled && Style.popoutElevationEnabled
    topLeftRadius: group.topRadius
    topRightRadius: group.topRadius
    bottomLeftRadius: group.bottomRadius
    bottomRightRadius: group.bottomRadius
}
