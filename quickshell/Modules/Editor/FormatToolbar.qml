pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.DCommon.FileBrowser
import qs.DCommon.Widgets

// Markdown formatting buttons and search, as a bar above or under the text or a rail beside it.
Item {
    id: root

    required property EditorPane editor
    property string edge: "bottom"
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property bool collapsed: SettingsData.formatToolbarCollapsed
    readonly property bool mirrored: I18n.isRtl && !vertical
    property real maxLength: 0

    readonly property bool canEdit: !editor.doc.readOnly
    readonly property real thickness: Style.buttonHeightM
    readonly property real button: Style.buttonHeightS
    readonly property real dividerLength: Style.spacingM
    readonly property real gap: Style.spacingS
    readonly property real inset: Style.spacingS
    readonly property bool searchShown: SettingsData.formatToolbarSearch
    readonly property real fab: Style.buttonHeightS + Style.spacingS
    readonly property real fabRoom: searchShown ? gap + fab : 0
    readonly property real room: Math.max(0, maxLength - fabRoom - inset * 2)
    readonly property var actions: editor.formatActions
    readonly property var history: [
        {
            "id": "undo",
            "icon": "undo",
            "label": I18n.tr("Undo", "formatting toolbar button"),
            "shortcut": "undo"
        },
        {
            "id": "redo",
            "icon": "redo",
            "label": I18n.tr("Redo", "formatting toolbar button"),
            "shortcut": "redo"
        }
    ]
    readonly property var placements: [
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
    readonly property int fixedCount: 2
    readonly property bool fitsAll: (history.length + actions.length + fixedCount) * button + dividerLength <= room
    readonly property int shownCount: fitsAll ? actions.length : Math.max(0, Math.min(actions.length, Math.floor(room / button) - fixedCount))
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
    readonly property string collapseIcon: {
        if (vertical)
            return collapsed ? "keyboard_arrow_down" : "keyboard_arrow_up";
        return collapsed === mirrored ? "keyboard_arrow_left" : "keyboard_arrow_right";
    }
    readonly property var overflow: fitsAll ? [] : history.concat(actions.slice(shownCount))
    readonly property real collapsedLength: button + inset * 2
    readonly property real expandedLength: (fitsAll ? history.length + actions.length + fixedCount : shownCount + fixedCount) * button + (fitsAll ? dividerLength : 0) + inset * 2
    // The pane keeps the toolbar centered; the pill grows and shrinks around that center. The buttons stay until it has closed.
    property real reveal: collapsed ? 0 : 1
    readonly property bool open: !collapsed || reveal > 0
    // Clamped: the spatial curve overshoots both ways.
    readonly property real pillLength: Math.max(collapsedLength, Math.min(maxLength - fabRoom, collapsedLength + (expandedLength - collapsedLength) * reveal))
    readonly property real span: pillLength + fabRoom

    function tooltip(label: string, shortcut: string): string {
        const keys = shortcut ? Shortcuts.hint(shortcut) : "";
        return keys ? I18n.tr("%1 (%2)", "tooltip, an action and its shortcut").arg(label).arg(keys) : label;
    }

    function allowed(id: string): bool {
        switch (id) {
        case "undo":
            return editor.canUndo;
        case "redo":
            return editor.canRedo;
        }
        return canEdit;
    }

    function run(id: string) {
        if (collapsed)
            return;
        switch (id) {
        case "undo":
            editor.undo();
            break;
        case "redo":
            editor.redo();
            break;
        default:
            editor.format(id);
            return;
        }
        editor.focusEditor();
    }

    // Bound, not set at open: the menu only learns its height once shown.
    readonly property point menuAt: {
        const atX = pill.x + clipper.x + buttons.x + menuButton.x;
        const atY = pill.y + clipper.y + buttons.y + menuButton.y;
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

    // The setting goes last: "off" unloads this toolbar.
    function place(placement: string) {
        menu.close();
        editor.focusEditor();
        SettingsData.formatToolbar = placement;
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

    Behavior on reveal {
        enabled: !Style.reduceMotion && !Style.motionOff

        DAnim {
            duration: Style.expressiveDurations.expressiveFastSpatial
            easing.bezierCurve: Style.expressiveCurves.expressiveFastSpatial
        }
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
        tooltipText: root.tooltip(label, shortcut)
        tooltipSide: root.tooltipSide
    }

    Rectangle {
        id: pill

        x: root.mirrored ? root.width - width : 0
        width: root.vertical ? root.thickness : root.pillLength
        height: root.vertical ? root.pillLength : root.thickness
        radius: Style.fullRadius(width, height)
        color: Style.foregroundColor(Style.chipSurface, true)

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

        // Clips the buttons as the pill closes. Not the pill itself, which would clip its shadow.
        Item {
            id: clipper

            anchors.fill: parent
            anchors.margins: root.inset
            clip: true

            Grid {
                id: buttons

                x: root.vertical ? (parent.width - width) / 2 : root.mirrored ? parent.width - width : 0
                y: root.vertical ? 0 : (parent.height - height) / 2
                columns: root.vertical ? 1 : root.history.length + root.actions.length + root.fixedCount + 1
                layoutDirection: root.mirrored ? Qt.RightToLeft : Qt.LeftToRight
                horizontalItemAlignment: Grid.AlignHCenter
                verticalItemAlignment: Grid.AlignVCenter

                ToolbarButton {
                    iconName: root.collapseIcon
                    label: root.collapsed ? I18n.tr("Expand toolbar", "formatting toolbar button") : I18n.tr("Collapse toolbar", "formatting toolbar button")
                    onClicked: SettingsData.formatToolbarCollapsed = !root.collapsed
                }

                Repeater {
                    model: root.history

                    ToolbarButton {
                        required property var modelData

                        visible: root.fitsAll && root.open
                        iconName: modelData.icon
                        label: modelData.label
                        shortcut: modelData.shortcut
                        enabled: root.allowed(modelData.id)
                        onClicked: root.run(modelData.id)
                    }
                }

                Item {
                    visible: root.fitsAll && root.open
                    width: root.vertical ? root.button : root.dividerLength
                    height: root.vertical ? root.dividerLength : root.button

                    Rectangle {
                        anchors.centerIn: parent
                        width: root.vertical ? parent.width - root.inset * 2 : Style.dividerWidth
                        height: root.vertical ? Style.dividerWidth : parent.height - root.inset * 2
                        color: Style.outlineVariant
                    }
                }

                Repeater {
                    model: root.actions

                    ToolbarButton {
                        required property var modelData
                        required property int index

                        visible: index < root.shownCount && root.open
                        iconName: modelData.icon
                        label: modelData.label
                        shortcut: modelData.shortcut ?? ""
                        enabled: root.allowed(modelData.id)
                        onClicked: root.run(modelData.id)
                    }
                }

                ToolbarButton {
                    id: menuButton

                    visible: root.open
                    iconName: root.vertical ? "more_horiz" : "more_vert"
                    label: I18n.tr("More options", "formatting toolbar button, opens hidden buttons and the toolbar placement")
                    onClicked: {
                        if (!root.collapsed)
                            menu.open();
                    }
                }
            }
        }
    }

    DFab {
        visible: root.searchShown
        x: root.vertical ? (root.thickness - width) / 2 : root.mirrored ? pill.x - root.gap - width : pill.width + root.gap
        y: root.vertical ? pill.height + root.gap : (root.thickness - height) / 2
        width: root.fab
        height: root.fab
        iconName: "search"
        colorRole: "secondaryContainer"
        focusPolicy: Qt.TabFocus
        tooltipText: root.tooltip(I18n.tr("Find", "formatting toolbar button"), "find")
        tooltipSide: root.tooltipSide
        onClicked: root.editor.openFind(false)
    }

    FileMenu {
        id: menu

        x: root.menuAt.x
        y: root.menuAt.y

        Repeater {
            model: root.overflow

            FileMenuItem {
                required property var modelData

                iconName: modelData.icon
                text: modelData.label
                shortcutText: modelData.shortcut ? Shortcuts.hint(modelData.shortcut) : ""
                enabled: root.allowed(modelData.id)
                onClicked: {
                    menu.close();
                    root.run(modelData.id);
                }
            }
        }

        FileMenuDivider {
            visible: root.overflow.length > 0
        }

        Repeater {
            model: root.placements

            FileMenuItem {
                required property var modelData

                iconName: modelData.icon
                text: modelData.label
                checked: SettingsData.formatToolbar === modelData.id
                onClicked: root.place(modelData.id)
            }
        }

        FileMenuDivider {}

        FileMenuItem {
            iconName: "search"
            checked: root.searchShown
            text: I18n.tr("Search Button", "formatting toolbar menu item that shows or hides the find button")
            onClicked: {
                menu.close();
                SettingsData.formatToolbarSearch = !root.searchShown;
            }
        }

        FileMenuItem {
            iconName: "visibility_off"
            text: I18n.tr("Hide", "formatting toolbar placement menu item, turns the toolbar off")
            onClicked: root.place("off")
        }
    }
}
