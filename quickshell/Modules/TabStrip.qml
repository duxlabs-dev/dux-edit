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
    property real tabTopGap: 0
    property int draggingIndex: -1
    property var order: []
    property var positions: []
    property var widths: []
    property real dragX: 0
    property real pressOffset: 0
    property bool populated: false
    property bool snapScroll: false
    property real entrySum: 0
    property real closingCount: 0
    readonly property real tabSpacing: connected ? Style.spacingS : Style.spacingXS
    readonly property real tabHeight: connected ? Math.max(0, height - tabTopGap) : Style.buttonHeightXS
    readonly property real hoverBottomGap: Math.max(Style.spacingXS, tabTopGap)
    readonly property real tabRadius: Style.cornerRadiusM
    readonly property real filletSize: connected ? Math.min(tabRadius, tabHeight / 2) : 0
    readonly property real tabMinWidth: Style.tabMinWidth * 2
    readonly property real tabMaxWidth: Style.fieldDefaultWidth
    readonly property real focusHeadroom: Style.spacingXS
    readonly property real buttonMargin: Style.spacingXS + Style.spacingXXS - filletSize
    // Whole pixels so a fractional row width cannot sawtooth the strapline against stripRoom.
    readonly property real stripRoom: Math.max(0, Math.floor(width - addButton.width - buttonMargin))
    readonly property bool motion: !Style.reduceMotion && !Style.motionOff
    // Where an eased contentX write is heading; layout() redirects if that overshoots nextMax.
    property real scrollTarget: 0
    // Exact fractional width keeps the right edge steady during resizes; layout() snaps each tab to integer pixels.
    readonly property real effectiveCount: Math.max(1, entrySum, closingCount)
    readonly property real tabWidth: Math.max(tabMinWidth, Math.min(tabMaxWidth, (stripRoom - filletSize * 2 - (effectiveCount - 1) * tabSpacing) / effectiveCount))

    NumberAnimation {
        id: closeAnim

        target: row
        property: "closingCount"
        duration: Style.expressiveDurations.expressiveEffects
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Style.expressiveCurves.expressiveEffects
        onFinished: row.closingCount = 0
    }

    Timer {
        id: populateTimer

        interval: 0
        onTriggered: row.populated = true
    }

    signal renameRequested(var doc)

    implicitHeight: Style.buttonHeightS
    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true

    function identityOrder() {
        return Array.from({
            "length": tabRepeater.count
        }, (_, index) => index);
    }

    function syncEntrySum() {
        let sum = 0;
        for (let i = 0; i < tabRepeater.count; i++) {
            const item = tabRepeater.itemAt(i);
            sum += item ? (item.entry ?? 1) : 1;
        }
        entrySum = sum;
    }

    // Behavior off: cancels a reveal that aimed past max while strip.width was still 0.
    function snapContentX(value) {
        scrollTarget = value;
        snapScroll = true;
        strip.contentX = value;
        snapScroll = false;
    }

    function layout() {
        let cursor = filletSize;
        let placed = false;
        const nextPos = [];
        const nextWidth = [];
        for (const index of draggingIndex >= 0 ? order : identityOrder()) {
            const item = tabRepeater.itemAt(index);
            if (!item)
                continue;
            const entry = item.entry ?? 1;
            if (placed)
                cursor += tabSpacing * entry;
            const left = Math.round(cursor);
            cursor += tabWidth * entry;
            const right = Math.round(cursor);
            nextPos[index] = left;
            nextWidth[index] = Math.max(0, right - left);
            placed = true;
        }
        positions = nextPos;
        widths = nextWidth;
        const prevMax = Math.max(0, strapline.width - strip.width);
        // A strip that still fits is already at the scroll limit.
        const pinnedRight = !LayoutMirroring.enabled && strip.contentX >= prevMax - 1;
        strapline.width = placed ? Math.max(0, Math.round(cursor + filletSize)) : 0;
        const nextMax = Math.max(0, strapline.width - strip.width);
        if (pinnedRight && nextMax > prevMax && currentIndex === tabRepeater.count - 1) {
            snapContentX(nextMax);
            return;
        }
        // Content fits: snap so a mid-flight Behavior (contentX still 0) cannot keep going.
        if (nextMax === 0) {
            snapContentX(0);
            return;
        }
        // Still overflowing: retarget the ease when it is heading past the new end.
        if (Math.max(strip.contentX, scrollTarget) > nextMax) {
            scrollTarget = nextMax;
            strip.contentX = nextMax;
        }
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
        if (strip.width <= 0)
            return;
        const item = tabRepeater.itemAt(index);
        if (!item)
            return;
        const leftEdge = Math.max(0, item.x - filletSize);
        const rightEdge = Math.min(strapline.width, item.x + item.width + filletSize);
        if (leftEdge < strip.contentX) {
            scrollTarget = leftEdge;
            strip.contentX = leftEdge;
            return;
        }
        if (rightEdge > strip.contentX + strip.width) {
            scrollTarget = rightEdge - strip.width;
            strip.contentX = scrollTarget;
        }
    }

    readonly property int currentIndex: Documents.currentIndex
    onCurrentIndexChanged: reveal(currentIndex)
    onConnectedChanged: layout()
    onFilletSizeChanged: layout()
    onStripRoomChanged: layout()
    // Opened or shrinking tabs can push the current one out of view; look again once the positions are in.
    onTabWidthChanged: {
        layout();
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
        anchors.topMargin: -row.focusHeadroom
        anchors.bottom: parent.bottom
        width: Math.min(row.stripRoom, strapline.width)
        wheelEnabled: false
        interactive: false
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        contentWidth: strapline.width
        contentHeight: height
        onWidthChanged: {
            const max = Math.max(0, contentWidth - width);
            if (max === 0 || contentX > max)
                row.snapContentX(max);
            row.revealCurrent();
        }

        Behavior on contentX {
            enabled: row.motion && row.draggingIndex < 0 && !row.snapScroll

            DAnim {
                duration: Style.expressiveDurations.expressiveEffects
                easing.bezierCurve: Style.expressiveCurves.expressiveEffects
            }
        }

        function scrollBy(delta) {
            row.scrollTarget = Math.max(0, Math.min(Math.max(0, contentWidth - width), contentX - delta));
            contentX = row.scrollTarget;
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
                onCountChanged: {
                    if (count === 0) {
                        populateTimer.stop();
                        closeAnim.stop();
                        row.populated = false;
                        row.entrySum = 0;
                        row.closingCount = 0;
                        return;
                    }
                    if (!row.populated)
                        populateTimer.restart();
                }
                onItemRemoved: {
                    const prev = row.effectiveCount;
                    row.syncEntrySum();
                    if (row.motion && row.populated && prev > row.entrySum) {
                        closeAnim.stop();
                        closeAnim.from = prev;
                        closeAnim.to = row.entrySum;
                        row.closingCount = prev;
                        closeAnim.start();
                    } else {
                        closeAnim.stop();
                        row.closingCount = 0;
                    }
                    row.reset();
                }

                StyledButton {
                    id: tab

                    required property int index
                    required property string tabId
                    readonly property EditorDocument doc: Documents.byTabId(tabId)
                    readonly property bool current: index === Documents.currentIndex
                    readonly property bool dragging: row.draggingIndex === index
                    readonly property bool closable: tabRepeater.count > 1
                    property real entry: 1
                    property bool ready: false
                    readonly property real pillRadius: Style.pillControls ? Style.fullRadius(width, height) : Style.cornerRadiusL
                    readonly property color contentColor: {
                        if (row.connected)
                            return current ? Style.onSurface : Style.onSurfaceVariant;
                        return current ? Style.onSelectedContainer : Style.onSurfaceVariant;
                    }

                    x: row.physicalX(dragging ? row.dragX : (row.positions[index] ?? row.filletSize), width)
                    z: dragging ? 2 : current ? 1 : 0
                    focusPolicy: Qt.TabFocus
                    implicitWidth: row.widths[index] ?? Math.round(row.tabWidth * entry)
                    y: row.connected ? strapline.height - height : row.focusHeadroom + (row.height - height) / 2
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
                    onEntryChanged: {
                        if (!ready)
                            return;
                        row.syncEntrySum();
                        row.layout();
                    }
                    Component.onCompleted: {
                        if (row.motion && row.populated) {
                            entry = 0;
                            entryAnim.start();
                        }
                        ready = true;
                        row.syncEntrySum();
                        row.reset();
                    }
                    onClicked: Documents.activate(index)
                    onDoubleClicked: {
                        if (tab.doc?.isDraft)
                            row.renameRequested(tab.doc);
                    }

                    NumberAnimation {
                        id: entryAnim

                        target: tab
                        property: "entry"
                        from: 0
                        to: 1
                        duration: Style.expressiveDurations.expressiveEffects
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Style.expressiveCurves.expressiveEffects
                        onFinished: {
                            if (tab.current)
                                row.revealCurrent();
                        }
                    }

                    // Concave flares that join the active tab into the toolbar row below.
                    Shape {
                        LayoutMirroring.enabled: false
                        x: -row.filletSize
                        y: tab.height - row.filletSize
                        width: row.filletSize
                        height: row.filletSize
                        opacity: Math.min(1, tab.entry * 2)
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
                        opacity: Math.min(1, tab.entry * 2)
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
                        anchors.verticalCenterOffset: -row.tabTopGap / 2
                        width: Style.dividerWidth
                        height: Style.iconSizeSmall
                        color: Style.outlineVariant
                        opacity: 0.6
                        visible: row.connected && !tab.current && tab.index < tabRepeater.count - 1 && (tab.index + 1) !== Documents.currentIndex && row.draggingIndex < 0
                    }

                    StateLayer {
                        control: tab
                        anchors.bottomMargin: row.connected ? row.hoverBottomGap : 0
                        bottomLeftRadius: row.connected ? row.tabRadius : tab.bottomLeftRadius
                        bottomRightRadius: row.connected ? row.tabRadius : tab.bottomRightRadius
                        hovered: !(row.connected && tab.current) && tab.hovered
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

                    Item {
                        anchors.fill: parent
                        anchors.bottomMargin: row.connected ? row.tabTopGap : 0
                        clip: true
                        opacity: Math.min(1, tab.entry * 2)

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
                    }

                    Behavior on x {
                        enabled: row.draggingIndex >= 0 && !tab.dragging && row.motion

                        DAnim {
                            duration: Style.expressiveDurations.expressiveEffects
                            easing.bezierCurve: Style.expressiveCurves.expressiveEffects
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
        anchors.leftMargin: strapline.width > 0 ? row.buttonMargin : 0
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
