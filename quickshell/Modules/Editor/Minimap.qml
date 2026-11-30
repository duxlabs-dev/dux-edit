pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets
import qs.DCommon.Common
import qs.DCommon.Widgets

// Loaded by URL only, so a runtime without TextMinimap leaves the editor working.
Item {
    id: root

    property TextEdit textEdit: null
    property DFlickable flickable: null
    property int tabWidth: 4

    readonly property real scrollRange: flickable ? Math.max(0, flickable.contentHeight - flickable.height) : 0

    function scrollTo(contentY) {
        if (!flickable)
            return;
        flickable.stopMomentum();
        flickable.contentY = Math.max(0, Math.min(scrollRange, contentY));
    }

    TextMinimap {
        id: minimap

        anchors.fill: parent
        document: root.textEdit?.textDocument ?? null
        contentY: root.flickable?.contentY ?? 0
        contentHeight: root.flickable?.contentHeight ?? 0
        viewportHeight: root.flickable?.height ?? 0
        documentY: root.textEdit?.topPadding ?? 0
        lineHeight: EditorMetrics.minimapLineHeight
        charWidth: EditorMetrics.minimapCharWidth
        tabWidth: root.tabWidth
        color: Style.onSurfaceVariant
    }

    Rectangle {
        y: minimap.sliderY
        width: parent.width
        height: Math.max(minimap.sliderHeight, EditorMetrics.minimapLineHeight)
        visible: root.flickable !== null && minimap.sliderHeight > 0
        color: pointer.pressed || pointer.containsMouse ? Style.onSurfaceVariant_30 : Style.onSurface_12
    }

    MouseArea {
        id: pointer

        // Where the slider was grabbed, so dragging keeps that point under the pointer.
        property real grab: 0

        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        onPressed: mouse => {
            if (mouse.y < minimap.sliderY || mouse.y >= minimap.sliderY + minimap.sliderHeight)
                root.scrollTo(minimap.contentYAt(mouse.y));
            grab = mouse.y - minimap.sliderY;
        }
        onPositionChanged: mouse => {
            if (pressed)
                root.scrollTo(minimap.contentYForSlider(mouse.y - grab));
        }
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => root.flickable?.forwardWheel(event)
        onActiveChanged: {
            if (!active)
                root.flickable?.forwardWheelEnd();
        }
    }
}
