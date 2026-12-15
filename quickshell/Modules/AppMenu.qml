pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.DCommon.Common
import qs.DCommon.FileBrowser
import qs.DCommon.Widgets

// DMenu hosted in a PopupWindow while blur is active so the compositor blurs behind it cleanly.
DMenu {
    id: menu

    readonly property bool translucent: Style.floatingWindowTransparency < 1
    // Custom cards to blur instead of the default background (e.g. handleMenu's two MenuGroupCards).
    property var blurTargets: null

    property Item homeParent: null
    property bool popupActive: false
    property bool menuClosing: false
    property var externalHost: null
    readonly property var activePopupHost: externalHost ?? popupLoader.item

    // Stays parented to the declaring Item so QsWindow lookup always finds the host window.
    readonly property Item hostProbe: Item {
        parent: menu.homeParent ?? menu.parent
        visible: false
    }

    readonly property Loader popupLoader: Loader {
        active: menu.popupActive

        sourceComponent: PopupWindow {
            id: popupWin

            property real mirrorX: 0
            property real mirrorY: 0
            property real mirrorWidth: 0
            property real mirrorHeight: 0
            readonly property Item anchorMirror: mirrorItem

            function targetRect(item) {
                if (!item || !item.visible || item.width <= 0 || item.height <= 0)
                    return Qt.rect(0, 0, 0, 0);
                void item.parent;
                void item.x;
                void item.y;
                void menu.x;
                void menu.y;
                void menu.opened;
                void menu.background?.parent?.x;
                void menu.background?.parent?.y;
                const point = item.mapToItem(popupWin.contentItem, 0, 0);
                return Qt.rect(point.x, point.y, item.width, item.height);
            }

            function subRect() {
                const sub = menu.submenu;
                const subBg = sub?.background ?? null;
                if (!sub || !sub.visible || !subBg || subBg.width <= 0 || subBg.height <= 0)
                    return Qt.rect(0, 0, 0, 0);
                void sub.x;
                void sub.y;
                void sub.opened;
                void subBg.parent?.x;
                void subBg.parent?.y;
                const point = subBg.mapToItem(popupWin.contentItem, 0, 0);
                return Qt.rect(point.x, point.y, subBg.width, subBg.height);
            }

            readonly property var primaryTarget: menu.blurTargets ? (menu.blurTargets[0] ?? null) : menu.background
            readonly property var secondaryTarget: menu.blurTargets ? (menu.blurTargets[1] ?? null) : null
            readonly property rect rect0: menu.visible && !menu.menuClosing ? targetRect(primaryTarget) : Qt.rect(0, 0, 0, 0)
            readonly property rect rect1: menu.visible && !menu.menuClosing ? targetRect(secondaryTarget) : Qt.rect(0, 0, 0, 0)
            readonly property rect rectSub: menu.visible && !menu.menuClosing ? subRect() : Qt.rect(0, 0, 0, 0)

            anchor.edges: Edges.Top | Edges.Left
            anchor.gravity: Edges.Bottom | Edges.Right
            anchor.adjustment: PopupAdjustment.None
            anchor.rect: Qt.rect(0, 0, 1, 1)
            color: "transparent"
            grabFocus: true
            visible: false

            BackgroundEffect.blurRegion: (visible && menu.visible && !menu.menuClosing && Style.blurLayersActive) ? blurRegion : null

            Region {
                id: blurRegion

                x: Math.round(popupWin.rect0.x)
                y: Math.round(popupWin.rect0.y)
                width: Math.round(popupWin.rect0.width)
                height: Math.round(popupWin.rect0.height)
                topLeftRadius: popupWin.primaryTarget?.topRadius ?? Style.cornerRadiusL
                topRightRadius: popupWin.primaryTarget?.topRadius ?? Style.cornerRadiusL
                bottomLeftRadius: popupWin.primaryTarget?.bottomRadius ?? Style.cornerRadiusL
                bottomRightRadius: popupWin.primaryTarget?.bottomRadius ?? Style.cornerRadiusL

                Region {
                    x: Math.round(popupWin.rect1.x)
                    y: Math.round(popupWin.rect1.y)
                    width: Math.round(popupWin.rect1.width)
                    height: Math.round(popupWin.rect1.height)
                    topLeftRadius: popupWin.secondaryTarget?.topRadius ?? Style.cornerRadiusL
                    topRightRadius: popupWin.secondaryTarget?.topRadius ?? Style.cornerRadiusL
                    bottomLeftRadius: popupWin.secondaryTarget?.bottomRadius ?? Style.cornerRadiusL
                    bottomRightRadius: popupWin.secondaryTarget?.bottomRadius ?? Style.cornerRadiusL
                }

                Region {
                    x: Math.round(popupWin.rectSub.x)
                    y: Math.round(popupWin.rectSub.y)
                    width: Math.round(popupWin.rectSub.width)
                    height: Math.round(popupWin.rectSub.height)
                    radius: Style.cornerRadiusL
                }
            }

            Item {
                id: mirrorItem

                x: popupWin.mirrorX
                y: popupWin.mirrorY
                width: popupWin.mirrorWidth
                height: popupWin.mirrorHeight
            }

            onVisibleChanged: {
                if (!visible && menu.visible)
                    menu.close();
            }

            Component.onDestruction: {
                if (menu.homeParent && (menu.parent === mirrorItem || menu.parent === popupWin.contentItem))
                    menu.parent = menu.homeParent;
            }
        }
    }

    function openAt(pointX, pointY) {
        x = pointX;
        y = pointY;
        openPopup();
    }

    function openPopup() {
        if (parentMenu === null && Style.blurLayersActive)
            attachPopupWindow();
        open();
    }

    function attachPopupWindow() {
        if (!homeParent)
            homeParent = menu.parent;
        const qsWin = hostProbe.QsWindow.window;
        if (!homeParent || !qsWin || qsWin.width <= 0 || qsWin.height <= 0)
            return false;
        popupActive = true;
        const win = popupLoader.item;
        if (!win) {
            popupActive = false;
            return false;
        }
        const origin = hostProbe.QsWindow.itemPosition(homeParent);
        win.anchor.window = qsWin;
        win.implicitWidth = qsWin.width;
        win.implicitHeight = qsWin.height;
        win.mirrorX = origin.x;
        win.mirrorY = origin.y;
        win.mirrorWidth = homeParent.width;
        win.mirrorHeight = homeParent.height;
        win.anchor.updateAnchor();
        win.visible = true;
        menu.parent = win.anchorMirror;
        return true;
    }

    function attachToHost(win) {
        if (!homeParent)
            homeParent = menu.parent;
        externalHost = win;
        menu.parent = win.contentItem;
    }

    function detachFromHost() {
        if (homeParent && menu.parent !== homeParent)
            menu.parent = homeParent;
        externalHost = null;
        if (popupActive) {
            if (popupLoader.item)
                popupLoader.item.visible = false;
            popupActive = false;
        }
    }

    Component.onCompleted: {
        if (!homeParent)
            homeParent = menu.parent;
    }

    onSubmenuChanged: {
        if (submenu && activePopupHost && typeof submenu.attachToHost === "function")
            submenu.attachToHost(activePopupHost);
    }

    onAboutToShow: menuClosing = false
    onAboutToHide: menuClosing = true
    onClosed: detachFromHost()

    background: Item {
        ElevationShadow {
            anchors.fill: parent
            level: Style.elevationLevel2
            fallbackOffset: Style.spacingXS
            targetRadius: Style.cornerRadiusL
            targetColor: menu.translucent ? Style.floatingWindowSurface : Style.cardSurface
            borderColor: Style.outlineMedium
            borderWidth: Style.layerOutlineWidth
            shadowEnabled: Style.elevationEnabled && Style.popoutElevationEnabled
        }
    }
}
