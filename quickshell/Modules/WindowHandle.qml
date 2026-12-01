import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

// Stands in for the title bar: drag to move, double-click to maximize, hold or right-click for the menu.
Item {
    id: root

    required property FloatingWindowControls controls
    readonly property bool hot: area.containsMouse || area.pressed
    readonly property bool motion: !Style.reduceMotion && !Style.motionOff

    // A point in this item, under the handle for a hold and at the pointer for a right-click.
    signal menuRequested(point at)

    implicitHeight: Style.spacingXL

    Rectangle {
        anchors.centerIn: parent
        width: root.hot ? Style.bottomSheetHandleWidth * 1.5 : Style.bottomSheetHandleWidth
        height: Style.bottomSheetHandleHeight
        radius: Style.fullRadius(width, height)
        color: root.hot ? Style.onSurfaceVariant : Style.onSurfaceVariant_40

        Behavior on width {
            enabled: root.motion

            DAnim {
                duration: Style.expressiveDurations.expressiveFastSpatial
                easing.bezierCurve: Style.expressiveCurves.expressiveFastSpatial
            }
        }

        Behavior on color {
            enabled: root.motion

            ColorAnimation {
                duration: Style.expressiveDurations.expressiveEffects
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Style.expressiveCurves.expressiveEffects
            }
        }
    }

    MouseArea {
        id: area

        property point origin
        // A system move takes the pointer, so it starts on the first real drag instead of on press, which leaves the press free for a hold.
        property bool moving: false

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.OpenHandCursor

        onPressed: mouse => {
            origin = Qt.point(mouse.x, mouse.y);
            moving = false;
        }
        onPositionChanged: mouse => {
            if (moving || !(pressedButtons & Qt.LeftButton))
                return;
            if (Math.abs(mouse.x - origin.x) < Qt.styleHints.startDragDistance && Math.abs(mouse.y - origin.y) < Qt.styleHints.startDragDistance)
                return;
            moving = true;
            root.controls.tryStartMove();
        }
        onPressAndHold: mouse => {
            if (moving || mouse.button !== Qt.LeftButton)
                return;
            root.menuRequested(Qt.point(root.width / 2, root.height));
        }
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.menuRequested(Qt.point(mouse.x, mouse.y));
        }
        onDoubleClicked: mouse => {
            if (mouse.button === Qt.LeftButton)
                root.controls.tryToggleMaximize();
        }
    }
}
