import QtQuick
import qs.DCommon.Common
import qs.Modules.Editor

// One card of the window's stack: the ends of the stack round fully, the joins stay tight.
Rectangle {
    property bool first: false
    property bool last: false

    readonly property real topRadius: first ? EditorMetrics.cardRadius : Style.groupedListInnerRadius
    readonly property real bottomRadius: last ? EditorMetrics.cardRadius : Style.groupedListInnerRadius

    // Solid while the window is see-through, so text never sits on the desktop.
    color: Style.foregroundColor(Style.cardSurface, true)
    topLeftRadius: topRadius
    topRightRadius: topRadius
    bottomLeftRadius: bottomRadius
    bottomRightRadius: bottomRadius
}
