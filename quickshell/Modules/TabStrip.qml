pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

DTabStrip {
    id: strip

    signal renameRequested(var doc)

    model: Documents.tabModel
    currentIndex: Documents.currentIndex
    tabInfo: (index, model) => {
        const doc = Documents.byTabId(model.tabId);
        return {
            "title": doc?.title ?? "",
            "tooltip": doc?.path ? AppPaths.shortenHome(doc.path) : "",
            "marked": doc?.dirty ?? false
        };
    }
    onActivated: index => Documents.activate(index)
    onTabDoubleClicked: index => {
        const doc = Documents.tabs[index];
        if (doc?.isDraft)
            renameRequested(doc);
    }
    onCloseRequested: index => Documents.closeTab(index, false)
    onMoveRequested: (from, to) => Documents.moveTab(from, to)
    onAddRequested: Documents.newDraft()
    onContextMenuRequested: (index, item, at) => {
        tabMenu.doc = Documents.tabs[index] ?? null;
        const point = item.mapToItem(strip, at.x, at.y);
        tabMenu.openAt(point.x, point.y);
    }

    AppMenu {
        id: tabMenu

        property EditorDocument doc: null
        readonly property int index: doc ? Documents.tabs.indexOf(doc) : -1

        width: Style.spacingXL * 12
        onClosed: doc = null

        DMenuItem {
            iconName: "close"
            text: I18n.tr("Close", "tab menu item")
            shortcutText: Shortcuts.hint("closeTab")
            onClicked: {
                const doc = tabMenu.doc;
                tabMenu.close();
                Documents.closeTab(Documents.tabs.indexOf(doc), false);
            }
        }

        DMenuItem {
            iconName: "tab_close"
            enabled: Documents.tabs.length > 1
            text: I18n.tr("Close Others", "tab menu item")
            onClicked: {
                const doc = tabMenu.doc;
                tabMenu.close();
                Documents.closeOthers(doc);
            }
        }

        DMenuItem {
            iconName: "tab_close_right"
            enabled: tabMenu.index >= 0 && tabMenu.index < Documents.tabs.length - 1
            text: I18n.tr("Close to the Right", "tab menu item")
            onClicked: {
                const doc = tabMenu.doc;
                tabMenu.close();
                Documents.closeToRight(doc);
            }
        }

        DMenuItem {
            iconName: "tab"
            enabled: Documents.closedTabs.length > 0
            text: I18n.tr("Reopen Closed Tab", "tab menu item")
            shortcutText: Shortcuts.hint("reopenTab")
            onClicked: {
                tabMenu.close();
                Documents.reopenClosedTab();
            }
        }

        DMenuDivider {}

        DMenuItem {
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

        DMenuItem {
            iconName: "edit"
            visible: tabMenu.doc?.isDraft ?? false
            text: I18n.tr("Rename…", "tab menu item that names an unsaved document")
            onClicked: {
                const doc = tabMenu.doc;
                tabMenu.close();
                strip.renameRequested(doc);
            }
        }
    }
}
