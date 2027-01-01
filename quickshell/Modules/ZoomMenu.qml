pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.DCommon.Widgets

// Zoom controls opened from the status bar.
AppMenu {
    id: root

    function sync() {
        field.text = I18n.tr("%1%", "status bar zoom level; %1 is a number").arg(SessionData.zoom);
        field.selectAll();
    }

    function apply() {
        const percent = parseInt(field.text);
        if (isNaN(percent)) {
            sync();
            return;
        }
        SessionData.setZoom(percent);
        close();
    }

    function handleKey(event) {
        const control = event.modifiers & Qt.ControlModifier;
        switch (event.key) {
        case Qt.Key_Up:
            SessionData.zoomBy(1);
            break;
        case Qt.Key_Down:
            SessionData.zoomBy(-1);
            break;
        case Qt.Key_Plus:
        case Qt.Key_Equal:
            if (!control)
                return;
            SessionData.zoomBy(1);
            break;
        case Qt.Key_Minus:
            if (!control)
                return;
            SessionData.zoomBy(-1);
            break;
        case Qt.Key_0:
            if (!control)
                return;
            SessionData.resetZoom();
            break;
        default:
            return;
        }
        event.accepted = true;
    }

    width: controls.width + leftPadding + rightPadding
    onAboutToShow: sync()
    onOpened: {
        field.forceActiveFocus();
        field.selectAll();
    }

    Row {
        id: controls

        spacing: Style.spacingXS

        Connections {
            target: SessionData
            enabled: root.visible
            function onZoomChanged() {
                root.sync();
            }
        }

        DActionButton {
            anchors.verticalCenter: parent.verticalCenter
            iconName: "remove"
            tooltipText: I18n.tr("Zoom Out", "zoom popup button")
            tooltipSide: "top"
            autoRepeat: true
            enabled: SessionData.zoom > SessionData.minZoom
            onClicked: SessionData.zoomBy(-1)
        }

        DTextField {
            id: field

            anchors.verticalCenter: parent.verticalCenter
            width: Style.spacingXL * 3
            fieldHeight: Style.buttonHeightS
            validator: RegularExpressionValidator {
                regularExpression: /[0-9]{0,3}%?/
            }
            Accessible.name: I18n.tr("Zoom", "zoom popup field and status bar tooltip")
            Keys.onPressed: event => root.handleKey(event)
            onAccepted: root.apply()
        }

        DActionButton {
            anchors.verticalCenter: parent.verticalCenter
            iconName: "add"
            tooltipText: I18n.tr("Zoom In", "zoom popup button")
            tooltipSide: "top"
            autoRepeat: true
            enabled: SessionData.zoom < SessionData.maxZoom
            onClicked: SessionData.zoomBy(1)
        }

        DButton {
            anchors.verticalCenter: parent.verticalCenter
            variant: "text"
            buttonHeight: Style.buttonHeightXS
            text: I18n.tr("Reset", "zoom popup button that returns to 100%")
            enabled: SessionData.zoom !== SessionData.defaultZoom
            onClicked: SessionData.resetZoom()
        }
    }
}
