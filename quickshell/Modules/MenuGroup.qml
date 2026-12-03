import QtQuick
import qs.DCommon.Common

// One segment of a grouped menu. Its card is drawn by MenuGroupCard in the menu's background, outside the menu's clip.
Item {
    id: root

    property bool first: false
    property bool last: false
    default property alias rows: column.children

    readonly property real outerRadius: Style.cornerRadiusL
    readonly property real rowRadius: Math.max(0, outerRadius - Style.spacingXS)
    readonly property real topRadius: first ? outerRadius : Style.groupedListInnerRadius
    readonly property real bottomRadius: last ? outerRadius : Style.groupedListInnerRadius
    readonly property real gap: first ? 0 : Style.groupedListGap

    width: parent?.width ?? 0
    implicitHeight: gap + column.height + Style.spacingXS * 2

    Column {
        id: column

        x: Style.spacingXS
        y: root.gap + Style.spacingXS
        width: root.width - Style.spacingXS * 2
    }
}
