pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.DCommon.FileBrowser
import qs.DCommon.Widgets
import qs.Modules

// Markdown formatting buttons, word wrap and search, as a bar above or under the text or a rail beside it.
Item {
    id: root

    required property var editor
    property string edge: "bottom"
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property bool mirrored: I18n.isRtl && !vertical
    property real maxLength: 0

    readonly property bool canEdit: !editor.doc.readOnly
    readonly property real thickness: Style.buttonHeightM
    readonly property real button: Style.buttonHeightS
    readonly property real gap: Style.spacingS
    readonly property real inset: Style.spacingS
    readonly property bool searchShown: SettingsData.formatToolbarSearch
    readonly property real fab: Style.buttonHeightS + Style.spacingS
    readonly property real fabRoom: searchShown ? gap + fab : 0
    readonly property var actions: editor.formatActions
    readonly property var placements: [
        {
            "id": "toolbar",
            "icon": "toolbar",
            "label": I18n.tr("In Toolbar", "formatting toolbar placement menu item")
        },
        {
            "id": "top",
            "icon": "align_vertical_top",
            "label": I18n.tr("Top", "formatting toolbar placement menu item")
        },
        {
            "id": "bottom",
            "icon": "align_vertical_bottom",
            "label": I18n.tr("Bottom", "formatting toolbar placement menu item")
        },
        {
            "id": "left",
            "icon": "align_horizontal_left",
            "label": I18n.tr("Left", "formatting toolbar placement menu item")
        },
        {
            "id": "right",
            "icon": "align_horizontal_right",
            "label": I18n.tr("Right", "formatting toolbar placement menu item")
        }
    ]
    readonly property string tooltipSide: {
        switch (edge) {
        case "right":
            return "left";
        case "left":
            return "right";
        case "top":
            return "bottom";
        }
        return "top";
    }
    // The buttons scroll when the pill is shorter than this; the menu button stays pinned at the end.
    readonly property real fullLength: (vertical ? buttons.height : buttons.width) + button + inset * 2
    readonly property real pillLength: Math.max(button * 2 + inset * 2, Math.min(maxLength - fabRoom, fullLength))
    readonly property real span: pillLength + fabRoom

    // Dim over the text at rest, lit while pointed at, scrolled, focused or showing its menu.
    readonly property real restOpacity: 0.4
    readonly property bool holdsFocus: {
        for (let item = root.Window.activeFocusItem; item; item = item.parent) {
            if (item === root)
                return true;
        }
        return false;
    }
    readonly property bool engaged: hover.hovered || menu.visible || strip.moving || holdsFocus
    property real lit: engaged ? 1 : 0
    readonly property real litOpacity: restOpacity + (1 - restOpacity) * lit
    readonly property color iconColor: mix(Style.onSurfaceVariant, Style.onSurface, lit)

    function mix(from: color, to: color, amount: real): color {
        return Qt.rgba(from.r + (to.r - from.r) * amount, from.g + (to.g - from.g) * amount, from.b + (to.b - from.b) * amount, from.a + (to.a - from.a) * amount);
    }

    function tooltip(label: string, shortcut: string): string {
        const keys = shortcut ? Shortcuts.hint(shortcut) : "";
        return keys ? I18n.tr("%1 (%2)", "tooltip, an action and its shortcut").arg(label).arg(keys) : label;
    }

    // Bound, not set at open: the menu only learns its height once shown.
    readonly property point menuAt: {
        const atX = pill.x + menuButton.x;
        const atY = pill.y + menuButton.y;
        const alongX = mirrored ? atX : atX + menuButton.width - menu.width;
        switch (edge) {
        case "right":
            return Qt.point(pill.x - menu.width - gap, atY + menuButton.height - menu.height);
        case "left":
            return Qt.point(pill.x + pill.width + gap, atY + menuButton.height - menu.height);
        case "top":
            return Qt.point(alongX, pill.y + pill.height + gap);
        }
        return Qt.point(alongX, pill.y - menu.height - gap);
    }

    function place(placement: string) {
        menu.close();
        editor.focusEditor();
        SettingsData.formatToolbar = placement;
    }

    // The setting goes last: hiding unloads this toolbar.
    function hide() {
        menu.close();
        editor.focusEditor();
        SettingsData.setFormatToolbarShown(editor.simple, false);
    }

    implicitWidth: vertical ? thickness : span
    implicitHeight: vertical ? span : thickness

    onEdgeChanged: {
        if (Style.reduceMotion)
            return;
        arrive.restart();
    }

    transform: Translate {
        id: shift
    }

    Behavior on lit {
        enabled: !Style.reduceMotion && !Style.motionOff

        DAnim {
            duration: Style.expressiveDurations.expressiveEffects
            easing.bezierCurve: Style.expressiveCurves.expressiveEffects
        }
    }

    HoverHandler {
        id: hover
    }

    ParallelAnimation {
        id: arrive

        NumberAnimation {
            target: root
            property: "opacity"
            from: 0
            to: 1
            duration: Style.expressiveDurations.expressiveEffects
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Style.expressiveCurves.expressiveEffects
        }

        NumberAnimation {
            target: shift
            property: "x"
            from: root.edge === "right" ? root.thickness : root.edge === "left" ? -root.thickness : 0
            to: 0
            duration: Style.expressiveDurations.expressiveFastSpatial
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Style.expressiveCurves.expressiveEffects
        }

        NumberAnimation {
            target: shift
            property: "y"
            from: root.edge === "bottom" ? root.thickness : root.edge === "top" ? -root.thickness : 0
            to: 0
            duration: Style.expressiveDurations.expressiveFastSpatial
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Style.expressiveCurves.expressiveEffects
        }
    }

    component ToolbarButton: DIconButton {
        property string shortcut: ""
        property string label: ""

        // A click keeps the focus, and with it the selection, in the editor.
        focusPolicy: Qt.TabFocus
        iconColor: root.iconColor
        tooltipText: root.tooltip(label, shortcut)
        tooltipSide: root.tooltipSide
    }

    Rectangle {
        id: pill

        x: root.mirrored ? root.width - width : 0
        width: root.vertical ? root.thickness : root.pillLength
        height: root.vertical ? root.pillLength : root.thickness
        radius: Style.fullRadius(width, height)
        color: root.mix(Style.foregroundColor(Style.cardSurface, true), Style.foregroundColor(Style.chipSurface, true), root.lit)
        opacity: root.litOpacity

        Loader {
            anchors.fill: parent
            z: -1
            active: Style.elevationEnabled
            sourceComponent: ElevationShadow {
                level: Style.elevationLevel2
                targetColor: pill.color
                targetRadius: pill.radius
            }
        }

        DFlickable {
            id: strip

            // Off while everything fits, so the wheel scrolls the text under the bar.
            readonly property bool overflows: root.vertical ? contentHeight > height : contentWidth > width

            x: root.inset + (root.mirrored ? menuButton.width : 0)
            y: root.inset
            width: pill.width - root.inset * 2 - (root.vertical ? 0 : menuButton.width)
            height: pill.height - root.inset * 2 - (root.vertical ? menuButton.height : 0)
            clip: true
            horizontal: !root.vertical
            // A sideways bar takes every wheel axis in the handlers below.
            wheelEnabled: root.vertical && overflows
            showScrollBar: false
            fadeEdges: false
            contentWidth: root.vertical ? width : buttons.width
            contentHeight: root.vertical ? buttons.height : height
            onWidthChanged: toStart()
            onContentWidthChanged: toStart()

            function toStart() {
                if (!root.mirrored)
                    return;
                contentX = Math.max(0, contentWidth - width);
            }

            function scrollBy(delta: real) {
                contentX = Math.max(0, Math.min(Math.max(0, contentWidth - width), contentX - delta));
            }

            function wheel(event: WheelEvent) {
                const point = event.pixelDelta.x || event.pixelDelta.y ? event.pixelDelta : event.angleDelta;
                if (Math.abs(point.x) > Math.abs(point.y)) {
                    scrollBy(point.x);
                    return;
                }
                // The vertical wheel walks the bar from its start, which is the right end when mirrored.
                scrollBy(root.mirrored ? -point.y : point.y);
            }

            function reveal(item: Item) {
                if (root.vertical) {
                    contentY = Math.max(item.y + item.height - height, Math.min(item.y, contentY));
                    return;
                }
                contentX = Math.max(item.x + item.width - width, Math.min(item.x, contentX));
            }

            WheelHandler {
                enabled: !root.vertical && strip.overflows
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => strip.wheel(event)
            }

            // A vertical WheelHandler never sees pure sideways input: thumb and tilt wheels, touchpad swipes.
            WheelHandler {
                enabled: !root.vertical && strip.overflows
                orientation: Qt.Horizontal
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    if (event.angleDelta.y === 0)
                        strip.wheel(event);
                }
            }

            Grid {
                id: buttons

                x: root.vertical ? (strip.width - width) / 2 : 0
                y: root.vertical ? 0 : (strip.height - height) / 2
                columns: root.vertical ? 1 : root.actions.length + 1
                layoutDirection: root.mirrored ? Qt.RightToLeft : Qt.LeftToRight
                horizontalItemAlignment: Grid.AlignHCenter
                verticalItemAlignment: Grid.AlignVCenter

                Repeater {
                    model: root.actions

                    ToolbarButton {
                        id: action

                        required property var modelData

                        iconName: modelData.icon
                        label: modelData.label
                        shortcut: modelData.shortcut ?? ""
                        enabled: root.canEdit
                        onActiveFocusChanged: {
                            if (activeFocus)
                                strip.reveal(action);
                        }
                        onClicked: root.editor.format(modelData.id)
                    }
                }

                ToolbarButton {
                    id: wrapButton

                    readonly property bool wrapping: root.editor.wrapping

                    iconName: "wrap_text"
                    label: I18n.tr("Word Wrap", "formatting toolbar button")
                    shortcut: "toggleWrap"
                    variant: wrapping ? "tonal" : "standard"
                    Accessible.checkable: true
                    Accessible.checked: wrapping
                    onActiveFocusChanged: {
                        if (activeFocus)
                            strip.reveal(wrapButton);
                    }
                    onClicked: root.editor.toggleWrap()
                }
            }
        }

        ToolbarButton {
            id: menuButton

            x: root.vertical ? (pill.width - width) / 2 : root.mirrored ? root.inset : pill.width - root.inset - width
            y: root.vertical ? pill.height - root.inset - height : (pill.height - height) / 2
            iconName: root.vertical ? "more_horiz" : "more_vert"
            label: I18n.tr("More options", "formatting toolbar button, opens the toolbar placement menu")
            onClicked: menu.openPopup()
        }
    }

    DFab {
        visible: root.searchShown
        x: root.vertical ? (root.thickness - width) / 2 : root.mirrored ? pill.x - root.gap - width : pill.width + root.gap
        y: root.vertical ? pill.height + root.gap : (root.thickness - height) / 2
        width: root.fab
        height: root.fab
        opacity: root.litOpacity
        iconName: "search"
        colorRole: "secondaryContainer"
        focusPolicy: Qt.TabFocus
        tooltipText: root.tooltip(I18n.tr("Find", "formatting toolbar button"), "find")
        tooltipSide: root.tooltipSide
        onClicked: root.editor.openFind(false)
    }

    AppMenu {
        id: menu

        x: root.menuAt.x
        y: root.menuAt.y

        Repeater {
            model: root.placements

            DMenuItem {
                required property var modelData

                iconName: modelData.icon
                text: modelData.label
                checked: SettingsData.formatToolbar === modelData.id
                onClicked: root.place(modelData.id)
            }
        }

        DMenuDivider {}

        DMenuItem {
            iconName: "search"
            checked: root.searchShown
            text: I18n.tr("Search Button", "formatting toolbar menu item that shows or hides the find button")
            onClicked: {
                menu.close();
                SettingsData.formatToolbarSearch = !root.searchShown;
            }
        }

        DMenuItem {
            iconName: "visibility_off"
            text: I18n.tr("Hide", "formatting toolbar placement menu item, turns the toolbar off")
            onClicked: root.hide()
        }
    }
}
