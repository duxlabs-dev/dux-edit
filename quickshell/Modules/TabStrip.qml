pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.Common
import qs.DCommon.Common
import qs.DCommon.FileBrowser
import qs.DCommon.Widgets
import qs.Services

// Document tabs sharing the strip's width; it scrolls once they reach their minimum.
// Not a DReorderList, which only lays out vertically.
Item {
    id: row

    property bool connected: true
    property int draggingIndex: -1
    property var order: []
    property var positions: []
    property real dragX: 0
    property real pressOffset: 0
    readonly property real tabSpacing: connected ? Style.spacingS : Style.spacingXS
    readonly property real tabHeight: connected ? Style.buttonHeightS : Style.buttonHeightXS
    readonly property real tabRadius: Style.cornerRadiusM
    readonly property real filletSize: connected ? Math.min(tabRadius, tabHeight / 2) : 0
    readonly property real tabMinWidth: Style.tabMinWidth * 2
    readonly property real tabMaxWidth: Style.fieldDefaultWidth
    readonly property real addGap: Style.spacingS - Math.min(Style.spacingXS, filletSize)
    readonly property real stripRoom: Math.max(0, width - addButton.width - addGap)
    readonly property bool motion: !Style.reduceMotion && !Style.motionOff
    // Eased on its own, so tabs resize when one opens or closes but follow a window resize at once.
    property real shownCount: Math.max(1, tabRepeater.count)
    readonly property real tabWidth: Math.round(Math.max(tabMinWidth, Math.min(tabMaxWidth, (stripRoom - filletSize * 2 - (shownCount - 1) * tabSpacing) / shownCount)))

    Behavior on shownCount {
        enabled: row.motion

        DAnim {
            duration: Style.expressiveDurations.expressiveFastSpatial
            easing.bezierCurve: Style.expressiveCurves.expressiveFastSpatial
        }
    }

    signal renameRequested(var doc)

    implicitHeight: Style.buttonHeightS + Style.spacingXS
    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true

    function identityOrder() {
        return Array.from({
            "length": tabRepeater.count
        }, (_, index) => index);
    }

    function layout() {
        let cursor = filletSize;
        const next = [];
        for (const index of draggingIndex >= 0 ? order : identityOrder()) {
            const item = tabRepeater.itemAt(index);
            if (!item)
                continue;
            next[index] = cursor;
            cursor += item.width + tabSpacing;
        }
        positions = next;
        strapline.width = tabRepeater.count > 0 ? Math.max(0, cursor - tabSpacing + filletSize) : 0;
        strip.contentX = Math.min(strip.contentX, Math.max(0, strapline.width - strip.width));
    }

    function reset() {
        draggingIndex = -1;
        order = identityOrder();
        layout();
        Qt.callLater(row.revealCurrent);
    }

    function physicalX(logical, width) {
        return row.LayoutMirroring.enabled ? strapline.width - logical - width : logical;
    }

    function logicalX(physical) {
        return row.LayoutMirroring.enabled ? strapline.width - physical : physical;
    }

    function begin(index, pointerX) {
        if (!tabRepeater.itemAt(index) || tabRepeater.count < 2)
            return;
        order = identityOrder();
        draggingIndex = index;
        pressOffset = pointerX - (positions[index] ?? filletSize);
        dragX = positions[index] ?? filletSize;
    }

    function dragTo(pointerX) {
        const item = tabRepeater.itemAt(draggingIndex);
        if (!item)
            return;
        dragX = Math.max(filletSize, Math.min(strapline.width - filletSize - item.width, pointerX - pressOffset));
        const from = order.indexOf(draggingIndex);
        let target = from;
        for (let slot = 0; slot < order.length; slot++) {
            const other = tabRepeater.itemAt(order[slot]);
            if (slot === from || !other)
                continue;
            const middle = positions[order[slot]] + other.width / 2;
            if (slot < from && dragX < middle)
                target = Math.min(target, slot);
            if (slot > from && dragX + item.width > middle)
                target = Math.max(target, slot);
        }
        if (target === from)
            return;
        const next = order.slice();
        next.splice(from, 1);
        next.splice(target, 0, draggingIndex);
        order = next;
        layout();
    }

    function finish() {
        const from = draggingIndex;
        if (from < 0)
            return;
        const to = order.indexOf(from);
        draggingIndex = -1;
        if (to !== from)
            Documents.moveTab(from, to);
        reset();
    }

    function reveal(index) {
        const item = tabRepeater.itemAt(index);
        if (!item)
            return;
        const leftEdge = Math.max(0, item.x - filletSize);
        const rightEdge = Math.min(strapline.width, item.x + item.width + filletSize);
        if (leftEdge < strip.contentX) {
            strip.contentX = leftEdge;
            return;
        }
        if (rightEdge > strip.contentX + strip.width)
            strip.contentX = rightEdge - strip.width;
    }

    readonly property int currentIndex: Documents.currentIndex
    onCurrentIndexChanged: reveal(currentIndex)
    onConnectedChanged: layout()
    onFilletSizeChanged: layout()
    // Opened or shrinking tabs can push the current one out of view; look again once the positions are in.
    onTabWidthChanged: {
        if (draggingIndex < 0)
            Qt.callLater(row.revealCurrent);
    }

    function revealCurrent() {
        reveal(currentIndex);
    }

    function openTabMenu(doc, item, point) {
        tabMenu.doc = doc;
        const at = item.mapToItem(row, point.x, point.y);
        tabMenu.openAt(at.x, at.y);
    }

    // Positions are kept by index, so reset after the repeater has moved its items.
    Connections {
        target: Documents.tabModel

        function onRowsMoved() {
            if (row.draggingIndex < 0)
                Qt.callLater(row.reset);
        }
    }

    DFlickable {
        id: strip

        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: Math.min(row.stripRoom, strapline.width)
        wheelEnabled: false
        interactive: false
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        contentWidth: strapline.width
        contentHeight: height
        onWidthChanged: row.revealCurrent()

        Behavior on contentX {
            enabled: row.motion && row.draggingIndex < 0

            DAnim {
                duration: Style.expressiveDurations.expressiveEffects
                easing.bezierCurve: Style.expressiveCurves.expressiveEffects
            }
        }

        function scrollBy(delta) {
            contentX = Math.max(0, Math.min(Math.max(0, contentWidth - width), contentX - delta));
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                if (event.angleDelta.y !== 0)
                    strip.scrollBy(event.angleDelta.y);
            }
        }

        // A vertical WheelHandler never sees pure sideways input: thumb and tilt wheels, touchpad swipes.
        WheelHandler {
            orientation: Qt.Horizontal
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                if (event.angleDelta.y === 0)
                    strip.scrollBy(event.angleDelta.x);
            }
        }

        Item {
            id: strapline

            height: strip.height

            Repeater {
                id: tabRepeater

                model: Documents.tabModel
                onItemRemoved: row.reset()

                StyledButton {
                    id: tab

                    required property int index
                    required property string tabId
                    readonly property EditorDocument doc: Documents.byTabId(tabId)
                    readonly property bool current: index === Documents.currentIndex
                    readonly property bool dragging: row.draggingIndex === index
                    readonly property bool closable: tabRepeater.count > 1
                    readonly property real pillRadius: Style.pillControls ? Style.fullRadius(width, height) : Style.cornerRadiusL
                    readonly property color contentColor: {
                        if (row.connected)
                            return current ? Style.onSurface : Style.onSurfaceVariant;
                        return current ? Style.onSelectedContainer : Style.onSurfaceVariant;
                    }

                    x: row.physicalX(dragging ? row.dragX : (row.positions[index] ?? row.filletSize), width)
                    z: dragging ? 2 : current ? 1 : 0
                    focusPolicy: Qt.TabFocus
                    implicitWidth: row.tabWidth
                    y: row.connected ? row.height - height : (row.height - height) / 2
                    implicitHeight: row.tabHeight
                    topLeftRadius: row.connected ? row.tabRadius : pillRadius
                    topRightRadius: row.connected ? row.tabRadius : pillRadius
                    bottomLeftRadius: row.connected ? 0 : pillRadius
                    bottomRightRadius: row.connected ? 0 : pillRadius
                    color: {
                        if (row.connected)
                            return current || dragging ? Style.foregroundColor(Style.cardSurface, true) : "transparent";
                        return current ? Style.selectedColor(true) : Style.foregroundColor(Style.hostChipSurface, true);
                    }
                    Accessible.role: Accessible.PageTab
                    Accessible.name: tab.doc?.title ?? ""
                    Accessible.selected: current
                    onWidthChanged: row.layout()
                    Component.onCompleted: row.reset()
                    onClicked: Documents.activate(index)
                    onDoubleClicked: {
                        if (tab.doc?.isDraft)
                            row.renameRequested(tab.doc);
                    }

                    // Concave flares that join the active tab into the toolbar row below.
                    Shape {
                        LayoutMirroring.enabled: false
                        x: -row.filletSize
                        y: tab.height - row.filletSize
                        width: row.filletSize
                        height: row.filletSize
                        visible: row.connected && tab.current && !tab.dragging && row.filletSize > 0
                        preferredRendererType: Shape.CurveRenderer

                        ShapePath {
                            strokeWidth: 0
                            fillColor: tab.color
                            startX: row.filletSize
                            startY: 0

                            PathArc {
                                x: 0
                                y: row.filletSize
                                radiusX: row.filletSize
                                radiusY: row.filletSize
                                direction: PathArc.Clockwise
                            }
                            PathLine {
                                x: row.filletSize
                                y: row.filletSize
                            }
                            PathLine {
                                x: row.filletSize
                                y: 0
                            }
                        }
                    }

                    Shape {
                        LayoutMirroring.enabled: false
                        x: tab.width
                        y: tab.height - row.filletSize
                        width: row.filletSize
                        height: row.filletSize
                        visible: row.connected && tab.current && !tab.dragging && row.filletSize > 0
                        preferredRendererType: Shape.CurveRenderer

                        ShapePath {
                            strokeWidth: 0
                            fillColor: tab.color
                            startX: 0
                            startY: 0

                            PathArc {
                                x: row.filletSize
                                y: row.filletSize
                                radiusX: row.filletSize
                                radiusY: row.filletSize
                                direction: PathArc.Counterclockwise
                            }
                            PathLine {
                                x: 0
                                y: row.filletSize
                            }
                            PathLine {
                                x: 0
                                y: 0
                            }
                        }
                    }

                    // Thin separator between adjacent inactive tabs.
                    Rectangle {
                        LayoutMirroring.enabled: false
                        x: row.LayoutMirroring.enabled ? -(row.tabSpacing + width) / 2 : tab.width + (row.tabSpacing - width) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: Style.dividerWidth
                        height: Style.iconSizeSmall
                        color: Style.outlineVariant
                        opacity: 0.6
                        visible: row.connected && !tab.current && tab.index < tabRepeater.count - 1 && (tab.index + 1) !== Documents.currentIndex && row.draggingIndex < 0
                    }

                    StateLayer {
                        control: tab
                        stateColor: tab.contentColor
                        tooltipText: tab.doc?.path ? AppPaths.shortenHome(tab.doc.path) : (title.truncated ? tab.doc?.title ?? null : null)
                    }

                    FocusRing {
                        visible: tab.visualFocus
                    }

                    TapHandler {
                        acceptedButtons: Qt.MiddleButton
                        onTapped: Documents.closeTab(tab.index, false)
                    }

                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: eventPoint => row.openTabMenu(tab.doc, tab, eventPoint.position)
                    }

                    Rectangle {
                        id: dirtyDot

                        anchors.left: parent.left
                        anchors.leftMargin: visible ? Style.spacingM : 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: visible ? Style.spacingXS + Style.spacingXXS : 0
                        height: width
                        radius: height / 2
                        color: row.connected && tab.current ? Style.primary : tab.contentColor
                        visible: tab.doc?.dirty ?? false
                    }

                    StyledText {
                        id: title

                        anchors.left: dirtyDot.visible ? dirtyDot.right : parent.left
                        anchors.leftMargin: dirtyDot.visible ? Style.spacingS : Style.spacingM
                        anchors.right: tab.closable ? closeButton.left : parent.right
                        anchors.rightMargin: tab.closable ? Style.spacingXXS : Style.spacingM
                        anchors.verticalCenter: parent.verticalCenter
                        text: tab.doc?.title ?? ""
                        color: tab.contentColor
                        font.pixelSize: Style.fontSizeMedium
                        font.weight: tab.current ? Style.fontWeightMedium : Style.fontWeight
                        horizontalAlignment: Text.AlignLeft
                        wrapMode: Text.NoWrap
                        maximumLineCount: 1
                        elide: Text.ElideRight
                    }

                    DActionButton {
                        id: closeButton

                        anchors.right: parent.right
                        anchors.rightMargin: Style.spacingXS
                        anchors.verticalCenter: parent.verticalCenter
                        visible: tab.closable
                        buttonSize: Style.buttonHeightXXS
                        iconName: "close"
                        iconSize: Style.iconSizeSmall
                        iconColor: tab.contentColor
                        tooltipText: I18n.tr("Close Tab", "tooltip on the button closing a tab")
                        onClicked: Documents.closeTab(tab.index, false)
                    }

                    Behavior on x {
                        enabled: row.draggingIndex >= 0 && !tab.dragging && row.motion

                        DAnim {
                            duration: Style.expressiveDurations.expressiveFastSpatial
                            easing.bezierCurve: Style.expressiveCurves.expressiveFastSpatial
                        }
                    }

                    DragHandler {
                        target: null
                        yAxis.enabled: false
                        enabled: tabRepeater.count > 1
                        onGrabChanged: (transition, point) => {
                            switch (transition) {
                            case PointerDevice.GrabExclusive:
                                row.begin(tab.index, row.logicalX(strapline.mapFromItem(null, point.scenePressPosition.x, 0).x));
                                row.dragTo(row.logicalX(strapline.mapFromItem(null, point.scenePosition.x, 0).x));
                                return;
                            case PointerDevice.UngrabExclusive:
                                row.finish();
                                return;
                            case PointerDevice.CancelGrabExclusive:
                                row.reset();
                                return;
                            }
                        }
                        onCentroidChanged: {
                            if (!active || !tab.dragging)
                                return;
                            row.dragTo(row.logicalX(strapline.mapFromItem(null, centroid.scenePosition.x, 0).x));
                        }
                    }
                }
            }
        }
    }

    DActionButton {
        id: addButton

        anchors.left: strip.right
        anchors.leftMargin: row.addGap
        anchors.verticalCenter: parent.verticalCenter
        focusPolicy: Qt.TabFocus
        buttonSize: Style.buttonHeightXS
        iconName: "add"
        iconSize: Style.iconSizeMedium
        iconColor: Style.onSurfaceVariant
        tooltipText: I18n.tr("New Tab", "tooltip on the button opening a new tab")
        onClicked: Documents.newDraft()
    }

    AppMenu {
        id: tabMenu

        property EditorDocument doc: null
        readonly property int index: doc ? Documents.tabs.indexOf(doc) : -1

        width: Style.spacingXL * 12
        onClosed: doc = null

        FileMenuItem {
            iconName: "close"
            text: I18n.tr("Close", "tab menu item")
            shortcutText: Shortcuts.hint("closeTab")
            onClicked: {
                const doc = tabMenu.doc;
                tabMenu.close();
                Documents.closeTab(Documents.tabs.indexOf(doc), false);
            }
        }

        FileMenuItem {
            iconName: "tab_close"
            enabled: Documents.tabs.length > 1
            text: I18n.tr("Close Others", "tab menu item")
            onClicked: {
                const doc = tabMenu.doc;
                tabMenu.close();
                Documents.closeOthers(doc);
            }
        }

        FileMenuItem {
            iconName: "tab_close_right"
            enabled: tabMenu.index >= 0 && tabMenu.index < Documents.tabs.length - 1
            text: I18n.tr("Close to the Right", "tab menu item")
            onClicked: {
                const doc = tabMenu.doc;
                tabMenu.close();
                Documents.closeToRight(doc);
            }
        }

        FileMenuItem {
            iconName: "tab"
            enabled: Documents.closedTabs.length > 0
            text: I18n.tr("Reopen Closed Tab", "tab menu item")
            shortcutText: Shortcuts.hint("reopenTab")
            onClicked: {
                tabMenu.close();
                Documents.reopenClosedTab();
            }
        }

        FileMenuDivider {}

        FileMenuItem {
            iconName: "content_copy"
            visible: tabMenu.doc !== null && !tabMenu.doc.isDraft
            text: I18n.tr("Copy Path", "tab menu item")
            onClicked: {
                const path = tabMenu.doc.path;
                tabMenu.close();
                Quickshell.clipboardText = path;
                ToastService.showInfo(I18n.tr("Path copied", "notice after copying a file path"));
            }
        }

        FileMenuItem {
            iconName: "edit"
            visible: tabMenu.doc?.isDraft ?? false
            text: I18n.tr("Rename…", "tab menu item that names an unsaved document")
            onClicked: {
                const doc = tabMenu.doc;
                tabMenu.close();
                row.renameRequested(doc);
            }
        }
    }
}
