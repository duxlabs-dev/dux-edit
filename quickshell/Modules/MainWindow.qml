pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Common
import qs.DCommon.FileBrowser
import qs.DCommon.Widgets
import qs.Modules.Dialogs
import qs.Modules.Editor
import qs.Services

// Header, tab strip, conflict banner, one editor pane per loaded tab, status bar, settings page and dialogs.
FloatingWindow {
    id: window

    // gone is true when the compositor has already closed the window.
    signal closeRequested(bool gone)
    signal quitRequested

    readonly property EditorDocument doc: Documents.current
    readonly property bool hasEditor: doc?.editor ? true : false
    readonly property bool canEdit: hasEditor && !doc.readOnly
    property bool settingsOpen: false
    property string settingsPage: ""
    // An open dialog owns the keyboard; Ctrl+W or Ctrl+Q behind it would act on what it asks about.
    readonly property bool dialogOpen: prompt.opened || inputDialog.opened
    readonly property int recentLimit: 10
    readonly property real menuWidth: Style.spacingXL * 12
    readonly property var previewModes: ["off", "split", "stack", "full"]
    readonly property var previewIcons: ["edit_note", "vertical_split", "horizontal_split", "visibility"]
    readonly property var previewLabels: [I18n.tr("Edit", "Markdown view showing only the editor"), I18n.tr("Side by Side", "Markdown view showing the editor and the preview side by side"), I18n.tr("Top and Bottom", "Markdown view showing the editor above the preview"), I18n.tr("Preview", "Markdown view showing only the preview")]
    readonly property string previewMode: doc?.previewMode ?? "off"
    readonly property int previewIndex: Math.max(0, previewModes.indexOf(previewMode))
    // The header has one split button for both orientations: off, split or stack, full.
    readonly property var previewSegments: [0, previewMode === "stack" ? 2 : 1, 3]
    readonly property bool markdownDoc: doc?.isMarkdown ?? false
    // The restored size until the window is mapped, so the header does not animate in from a zero width.
    readonly property real headerWidth: width > 0 ? width : implicitWidth
    readonly property bool compactHeader: headerWidth < Style.mediumBreakpoint
    readonly property bool narrowHeader: headerWidth < Style.smallBreakpoint
    readonly property bool headerMotion: !Style.reduceMotion && !Style.motionOff
    readonly property real cardInset: EditorMetrics.cardInset(headerWidth)
    readonly property bool showTabs: !(Documents.simple && Documents.tabs.length === 1)
    readonly property bool canSave: doc !== null && doc.loaded && (doc.dirty || (doc.isDraft && doc.charCount > 0))

    function canCall(name) {
        return typeof doc?.editor?.[name] === "function";
    }

    function callPane(name) {
        if (!canCall(name))
            return;
        settingsOpen = false;
        doc.editor[name]();
    }

    function toggleWrap() {
        if (!canCall("toggleWrap"))
            return;
        doc.editor.toggleWrap();
        Documents.storeSession();
    }

    function menuAction(menu, id) {
        menu.close();
        runAction(id);
    }

    // A menu closing leaves the focus on the window, so an edit made from it gives the focus back.
    function editAction(menu, id) {
        menuAction(menu, id);
        doc?.editor?.focusEditor();
    }

    function droppedPaths(urls) {
        const paths = [];
        for (const url of urls) {
            const text = url.toString();
            const path = text.startsWith("file:///") ? decodeURIComponent(text.substring(7)) : "";
            if (path !== "")
                paths.push(path);
        }
        return paths;
    }

    function cyclePreview() {
        if (!doc?.isMarkdown)
            return;
        setPreviewMode(previewModes[(previewModes.indexOf(doc.previewMode) + 1) % previewModes.length]);
    }

    function setPreviewMode(mode) {
        if (!doc?.isMarkdown || doc.previewMode === mode)
            return;
        doc.previewMode = mode;
        doc.previewChosen = true;
        Documents.storeSession();
    }

    // A second click on the split button turns the split the other way.
    function chooseSegment(index) {
        switch (index) {
        case 0:
            choosePreviewMode("off");
            return;
        case 1:
            choosePreviewMode(previewMode === "split" ? "stack" : "split");
            return;
        }
        choosePreviewMode("full");
    }

    function choosePreviewMode(mode) {
        setPreviewMode(mode);
        // A full preview hides the editor, which must not take the keys.
        if (mode !== "full")
            doc?.editor?.focusEditor();
    }

    function saveFromHeader() {
        runAction("save");
        doc?.editor?.focusEditor();
    }

    function openHandleMenu(at) {
        const point = handle.mapToItem(root, at.x, at.y);
        windowMenu.openAt(Math.max(0, Math.min(root.width - windowMenu.width, point.x - windowMenu.width / 2)), point.y);
    }

    function openMenuBelow(menu, button) {
        const point = button.mapToItem(root, button.width, button.height);
        menu.openAt(point.x - menu.width, point.y);
    }

    function cycleTab(step) {
        Documents.cycle(step);
    }

    function openFind(withReplace) {
        if (!hasEditor)
            return;
        settingsOpen = false;
        doc.editor.openFind(withReplace);
    }

    function goToLine() {
        if (!hasEditor)
            return;
        settingsOpen = false;
        const target = doc;
        inputDialog.acceptLabel = I18n.tr("Go", "button that moves the cursor to a line");
        inputDialog.placeholderText = I18n.tr("Line or line:column", "placeholder of the go to line field");
        inputDialog.show(I18n.tr("Go to Line", "dialog title"), String(target.cursorLine), text => {
            const parts = text.split(/[:,]/).map(part => parseInt(part.trim(), 10));
            if (!(parts[0] > 0) || !target.editor)
                return;
            target.editor.gotoLine(parts[0], parts[1] > 0 ? parts[1] : 0);
        });
    }

    function renameDraft(target) {
        inputDialog.acceptLabel = I18n.tr("Rename", "button that renames a document");
        inputDialog.placeholderText = "";
        inputDialog.show(I18n.tr("Rename Document", "dialog title"), target.title, text => {
            target.setTitle(text.trim());
            Documents.storeSession();
        });
    }

    function editSyntaxColor(role, label, current) {
        inputDialog.acceptLabel = I18n.tr("Apply", "button that applies a color");
        inputDialog.placeholderText = "#rrggbb";
        inputDialog.show(I18n.tr("Color for %1", "dialog title; %1 is a syntax role such as keyword").arg(label), current, text => {
            const color = text.trim();
            if (!/^#[0-9a-fA-F]{6}$/.test(color)) {
                ToastService.showError(I18n.tr("Use a color like #3366cc.", "error for a malformed color"));
                return;
            }
            SettingsData.setSyntaxColor(role, color.toLowerCase());
        });
    }

    function runAction(id) {
        switch (id) {
        case "new":
            Documents.newDraft();
            return;
        case "open":
            Documents.openWithDialog();
            return;
        case "save":
            Documents.saveCurrent();
            return;
        case "saveAs":
            Documents.saveCurrentAs();
            return;
        case "quit":
            quitRequested();
            return;
        case "closeTab":
            Documents.closeTab(Documents.currentIndex, false);
            return;
        case "reopenTab":
            Documents.reopenClosedTab();
            return;
        case "nextTab":
            cycleTab(1);
            return;
        case "previousTab":
            cycleTab(-1);
            return;
        case "moveTabLeft":
            Documents.moveCurrent(-1);
            return;
        case "moveTabRight":
            Documents.moveCurrent(1);
            return;
        case "tab1":
        case "tab2":
        case "tab3":
        case "tab4":
        case "tab5":
        case "tab6":
        case "tab7":
        case "tab8":
            Documents.activate(parseInt(id.substring(3), 10) - 1);
            return;
        case "lastTab":
            Documents.activate(Documents.tabs.length - 1);
            return;
        case "undo":
        case "redo":
        case "copyAll":
        case "findNext":
        case "findPrevious":
        case "deleteLines":
        case "duplicate":
        case "moveLinesUp":
        case "moveLinesDown":
        case "selectLine":
        case "joinLines":
        case "sortLines":
        case "upperCase":
        case "lowerCase":
        case "titleCase":
            callPane(id);
            return;
        case "toggleWrap":
            toggleWrap();
            return;
        case "fullscreen":
            window.fullscreen = !window.fullscreen;
            return;
        case "discardChanges":
            Documents.discardChanges(doc);
            return;
        case "find":
            openFind(false);
            return;
        case "replace":
            openFind(true);
            return;
        case "goToLine":
            goToLine();
            return;
        case "preview":
            cyclePreview();
            return;
        case "zoomIn":
            zoom(1);
            return;
        case "zoomOut":
            zoom(-1);
            return;
        case "zoomReset":
            zoom(0);
            return;
        case "settings":
            settingsOpen = !settingsOpen;
            return;
        }
    }

    function toggleSimple() {
        if (Documents.simple) {
            Documents.simpleOverride = false;
            SettingsData.viewMode = "advanced";
            return;
        }
        SettingsData.viewMode = "simple";
    }

    function zoom(step) {
        SettingsData.setFontSize(step === 0 ? SettingsData.defaultFontSize : SettingsData.fontSize + step);
    }

    title: doc ? doc.title : I18n.tr("Dux Edit", "application name")
    implicitWidth: SessionData.windowWidth
    implicitHeight: SessionData.windowHeight
    minimumSize: Qt.size(EditorMetrics.windowMinWidth, EditorMetrics.windowMinHeight)
    color: Style.floatingWindowSurface
    surfaceFormat.opaque: false

    onWidthChanged: {
        if (width > 0)
            SessionData.windowWidth = Math.round(width);
    }
    onHeightChanged: {
        if (height > 0)
            SessionData.windowHeight = Math.round(height);
    }
    onClosed: window.closeRequested(true)
    Component.onCompleted: Documents.resume()

    Instantiator {
        model: Shortcuts.bound

        Shortcut {
            required property var modelData

            enabled: !window.dialogOpen
            sequences: Shortcuts.sequences(modelData)
            onActivated: window.runAction(modelData.id)
        }
    }

    Instantiator {
        model: PluginService.commands.filter(command => !!command.shortcut)

        Shortcut {
            required property var modelData

            enabled: !window.dialogOpen
            sequences: [modelData.shortcut]
            onActivated: modelData.run?.()
        }
    }

    Connections {
        target: Documents

        function onCloseConfirmationNeeded(doc) {
            prompt.ask({
                "title": I18n.tr("Save Changes to %1?", "dialog title; %1 is a document name").arg(doc.title),
                "message": I18n.tr("Your changes will be lost if you don't save them.", "dialog message when closing a tab with unsaved changes"),
                "actions": [
                    {
                        "label": I18n.tr("Don't Save", "button that closes a tab and drops its changes"),
                        "danger": true,
                        "run": () => Documents.closeTab(Documents.tabs.indexOf(doc), true)
                    },
                    {
                        "label": I18n.tr("Save", "button that saves a document"),
                        "run": () => Documents.saveAndClose(doc)
                    }
                ]
            });
        }

        function onLargeFileConfirmationNeeded(doc, size) {
            prompt.ask({
                "title": I18n.tr("Open Large File?", "dialog title"),
                "message": I18n.tr("%1 is %2 MB. Large files use a lot of memory and open without highlighting.", "dialog message; %1 is a file name, %2 a size").arg(doc.title).arg((size / 1048576).toFixed(1)),
                "actions": [
                    {
                        "label": I18n.tr("Open", "button that opens a file"),
                        "run": () => Documents.confirmLargeFile(doc)
                    }
                ],
                "cancel": () => Documents.removeTab(doc)
            });
        }

        function onPromptRequested(request) {
            prompt.ask(request);
        }
    }

    component HeaderSlot: Item {
        id: slot

        required property bool shown
        property real reveal: shown ? 1 : 0
        readonly property Item control: children.length > 0 ? children[0] : null

        anchors.verticalCenter: parent?.verticalCenter
        width: (control?.width ?? 0) * reveal
        height: control?.height ?? 0
        visible: reveal > 0
        opacity: reveal
        clip: reveal < 1

        Behavior on reveal {
            enabled: window.headerMotion

            DAnim {
                duration: Style.expressiveDurations.expressiveEffects
                easing.bezierCurve: Style.expressiveCurves.expressiveEffects
            }
        }
    }

    FloatingWindowControls {
        id: windowControls
        targetWindow: window
    }

    Loader {
        active: Style.blurLayersActive

        sourceComponent: WindowBlur {
            targetWindow: window
            blurWidth: window.width
            blurHeight: window.height
        }
    }

    Item {
        id: root

        anchors.fill: parent

        WindowHandle {
            id: handle

            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            visible: !SettingsData.titleBar
            height: visible ? implicitHeight : 0
            controls: windowControls
            onMenuRequested: at => window.openHandleMenu(at)
        }

        DWindowHeader {
            id: header

            anchors.top: handle.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            visible: SettingsData.titleBar
            height: visible ? implicitHeight : 0
            verticalPadding: Style.spacingS
            controls: windowControls
            // Drawn by titleRow instead, next to its save button.
            title: ""
            titleAlignment: Text.AlignLeft
            onCloseRequested: window.closeRequested(false)

            // Faded and disabled under settings rather than hidden: a header with no actions collapses under compositor decorations.
            Row {
                anchors.verticalCenter: parent.verticalCenter
                opacity: window.settingsOpen ? 0 : 1
                enabled: !window.settingsOpen
                spacing: Style.spacingXS

                HeaderSlot {
                    shown: window.markdownDoc && !window.compactHeader

                    DButtonGroup {
                        size: "small"
                        iconOnly: true
                        minButtonWidth: Style.buttonHeightXS
                        buttonPadding: Style.spacingS
                        optionIconSize: Style.iconSizeMedium
                        currentIndex: window.previewSegments.indexOf(window.previewIndex)
                        model: window.previewSegments.map(index => ({
                                    "icon": window.previewIcons[index],
                                    "text": window.previewLabels[index]
                                }))
                        onSelectionChanged: (index, selected) => {
                            if (selected)
                                window.chooseSegment(index);
                        }
                    }
                }

                HeaderSlot {
                    shown: window.markdownDoc && window.compactHeader && !window.narrowHeader

                    DActionButton {
                        id: previewButton

                        iconName: window.previewIcons[window.previewIndex]
                        tooltipText: I18n.tr("Markdown View", "tooltip on the button choosing between the editor and the Markdown preview")
                        onClicked: window.openMenuBelow(previewMenu, previewButton)
                    }
                }

                DActionButton {
                    id: menuButton

                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "more_vert"
                    tooltipText: I18n.tr("Menu", "tooltip on the window menu button")
                    onClicked: window.openMenuBelow(windowMenu, menuButton)
                }
            }
        }

        // Stays the window drag area; only the save button takes presses.
        Row {
            id: titleRow

            anchors.left: header.left
            anchors.leftMargin: header.edgeInset
            anchors.verticalCenter: header.verticalCenter
            width: Math.max(0, header.width - header.edgeInset - header.buttonsReserve)
            spacing: Style.spacingXS
            visible: !window.settingsOpen && header.visible
            LayoutMirroring.enabled: I18n.isRtl
            LayoutMirroring.childrenInherit: true

            DActionButton {
                id: titleSaveButton

                anchors.verticalCenter: parent.verticalCenter
                visible: window.doc?.dirty ?? false
                enabled: window.canSave
                iconName: "save"
                iconColor: Style.primary
                tooltipText: Shortcuts.hint("save") ? I18n.tr("Save (%1)", "tooltip on the save button by the title; %1 is its shortcut").arg(Shortcuts.hint("save")) : I18n.tr("Save", "tooltip on the save button by the title")
                onClicked: window.saveFromHeader()
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, titleRow.width - (titleSaveButton.visible ? titleSaveButton.width + titleRow.spacing : 0))
                visible: !header.compositorDecorated
                text: window.title
                font.pixelSize: Style.fontSizeLarge
                font.weight: Style.fontWeightMedium
                color: Style.surfaceText
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
            }
        }

        TabStrip {
            id: tabStrip

            // Hidden under settings, or they show through a see-through page.
            opacity: window.settingsOpen ? 0 : 1
            anchors.top: header.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: window.cardInset
            anchors.rightMargin: window.cardInset
            visible: window.showTabs
            height: visible ? implicitHeight : 0
            onRenameRequested: target => window.renameDraft(target)
        }

        Rectangle {
            id: card

            opacity: window.settingsOpen ? 0 : 1
            anchors.top: tabStrip.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.topMargin: window.showTabs ? Style.spacingXS : 0
            anchors.leftMargin: window.cardInset
            anchors.rightMargin: window.cardInset
            anchors.bottomMargin: window.cardInset
            radius: EditorMetrics.cardRadius
            // Solid while the window is see-through, so text never sits on the desktop.
            color: Style.foregroundColor(Style.cardSurface, true)
            clip: true

            ConflictBanner {
                id: banner

                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: visible ? Style.spacingS : 0
                radius: Style.cornerRadiusM
                doc: window.doc
            }

            Rectangle {
                id: lostBanner

                anchors.top: banner.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: visible ? Style.spacingS : 0
                visible: Backend.lost
                implicitHeight: visible ? lostText.implicitHeight + Style.spacingS * 2 : 0
                height: implicitHeight
                radius: Style.cornerRadiusM
                color: Style.errorContainer

                StyledText {
                    id: lostText

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Style.spacingM
                    anchors.rightMargin: Style.spacingM
                    text: I18n.tr("Dux Edit lost the connection to its core. Nothing can be saved: copy your unsaved work elsewhere, then restart the app.", "banner shown when the backend process died")
                    color: Style.onErrorContainer
                    font.pixelSize: Style.fontSizeMedium
                    wrapMode: Text.WordWrap
                }
            }

            Item {
                id: content

                anchors.top: lostBanner.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: status.top

                Repeater {
                    model: Documents.tabModel

                    Loader {
                        id: paneLoader

                        required property string tabId
                        required property int index
                        readonly property EditorDocument doc: Documents.byTabId(tabId)

                        anchors.fill: parent
                        // An editor holds roughly 80 MB per MB of text, so tabs load on first use.
                        active: paneLoader.doc !== null && (paneLoader.doc.loaded || paneLoader.doc.loading)
                        visible: paneLoader.index === Documents.currentIndex
                        onLoaded: paneLoader.focusIfShown()
                        onVisibleChanged: paneLoader.focusIfShown()

                        function focusIfShown() {
                            if (!paneLoader.visible || window.settingsOpen)
                                return;
                            paneLoader.item?.focusEditor();
                        }

                        sourceComponent: EditorPane {
                            doc: paneLoader.doc
                        }
                    }
                }
            }

            StatusBar {
                id: status

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                sheetHost: root
                doc: window.doc
                simple: Documents.simple
            }
        }

        Loader {
            id: settingsLoader

            anchors.top: header.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            active: window.settingsOpen
            onLoaded: item.focusPage()
            onActiveChanged: {
                if (!active)
                    window.doc?.editor?.focusEditor();
            }

            sourceComponent: SettingsView {
                // Sized up front so the first page is picked for the real width.
                width: settingsLoader.width
                height: settingsLoader.height
                page: window.settingsPage
                onPageChanged: window.settingsPage = page
                onCloseRequested: window.settingsOpen = false
                onColorEditRequested: (role, label, current) => window.editSyntaxColor(role, label, current)
            }
        }

        // Above the editors, so a dragged file opens instead of landing in the text as its URL.
        DropArea {
            id: fileDrop

            anchors.top: header.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            keys: ["text/uri-list"]
            onEntered: drag => {
                if (window.droppedPaths(drag.urls).length === 0)
                    drag.accepted = false;
            }
            onDropped: drop => {
                const paths = window.droppedPaths(drop.urls);
                if (paths.length === 0)
                    return;
                drop.acceptProposedAction();
                window.settingsOpen = false;
                Documents.openPaths(paths, 0, 0);
            }

            Rectangle {
                anchors.fill: parent
                visible: fileDrop.containsDrag
                color: Style.primaryHover
                border.width: Style.outlineWidthFocused
                border.color: Style.primary
            }
        }

        FileMenu {
            id: windowMenu

            width: window.menuWidth

            FileMenuItem {
                iconName: "folder_open"
                text: I18n.tr("Open…", "window menu item that opens files")
                shortcutText: Shortcuts.hint("open")
                onClicked: window.menuAction(windowMenu, "open")
            }

            FileMenuItem {
                iconName: "history"
                enabled: SessionData.recentFiles.length > 0
                submenu: true
                text: I18n.tr("Open Recent", "window menu item")
                onClicked: windowMenu.openSubmenu(recentMenu)
            }

            FileMenuItem {
                iconName: "save"
                enabled: window.canSave
                text: I18n.tr("Save", "window menu item")
                shortcutText: Shortcuts.hint("save")
                onClicked: window.menuAction(windowMenu, "save")
            }

            FileMenuItem {
                iconName: "save_as"
                enabled: window.doc?.loaded ?? false
                text: I18n.tr("Save As…", "window menu item")
                shortcutText: Shortcuts.hint("saveAs")
                onClicked: window.menuAction(windowMenu, "saveAs")
            }

            FileMenuItem {
                iconName: "restore_page"
                enabled: window.doc !== null && window.doc.loaded && !window.doc.isDraft && window.doc.dirty
                danger: true
                text: I18n.tr("Discard Changes…", "window menu item that reloads the file and drops unsaved edits")
                onClicked: window.menuAction(windowMenu, "discardChanges")
            }

            FileMenuDivider {}

            FileMenuItem {
                iconName: "undo"
                enabled: window.hasEditor && window.doc.editor.canUndo
                text: I18n.tr("Undo", "window menu item")
                shortcutText: Shortcuts.hint("undo")
                onClicked: window.editAction(windowMenu, "undo")
            }

            FileMenuItem {
                iconName: "redo"
                enabled: window.hasEditor && window.doc.editor.canRedo
                text: I18n.tr("Redo", "window menu item")
                shortcutText: Shortcuts.hint("redo")
                onClicked: window.editAction(windowMenu, "redo")
            }

            FileMenuItem {
                iconName: "content_copy"
                enabled: window.hasEditor && window.canCall("copyAll")
                text: I18n.tr("Copy All", "window menu item that copies the whole document")
                shortcutText: Shortcuts.hint("copyAll")
                onClicked: window.editAction(windowMenu, "copyAll")
            }

            FileMenuItem {
                iconName: "format_list_bulleted"
                enabled: window.canEdit
                submenu: true
                text: I18n.tr("Lines and Case", "window menu item opening line and letter case commands")
                onClicked: windowMenu.openSubmenu(linesMenu)
            }

            FileMenuDivider {}

            FileMenuItem {
                iconName: "tab"
                enabled: Documents.closedTabs.length > 0
                text: I18n.tr("Reopen Closed Tab", "window menu item")
                shortcutText: Shortcuts.hint("reopenTab")
                onClicked: window.menuAction(windowMenu, "reopenTab")
            }

            FileMenuDivider {}

            FileMenuItem {
                iconName: "search"
                enabled: window.hasEditor
                text: I18n.tr("Find", "window menu item")
                shortcutText: Shortcuts.hint("find")
                onClicked: window.menuAction(windowMenu, "find")
            }

            FileMenuItem {
                iconName: "find_replace"
                enabled: window.hasEditor
                text: I18n.tr("Replace", "window menu item")
                shortcutText: Shortcuts.hint("replace")
                onClicked: window.menuAction(windowMenu, "replace")
            }

            FileMenuItem {
                iconName: "format_list_numbered"
                enabled: window.hasEditor
                text: I18n.tr("Go to Line…", "window menu item")
                shortcutText: Shortcuts.hint("goToLine")
                onClicked: window.menuAction(windowMenu, "goToLine")
            }

            FileMenuDivider {}

            FileMenuItem {
                iconName: window.previewIcons[window.previewIndex]
                visible: (window.narrowHeader || !header.visible) && window.markdownDoc
                submenu: true
                text: I18n.tr("Markdown View", "window menu item choosing between the editor and the Markdown preview")
                onClicked: windowMenu.openSubmenu(previewMenu)
            }

            FileMenuItem {
                iconName: "wrap_text"
                enabled: window.hasEditor && window.canCall("toggleWrap")
                checked: window.doc?.editor?.wrapping ?? false
                text: I18n.tr("Word Wrap", "window menu item")
                shortcutText: Shortcuts.hint("toggleWrap")
                onClicked: window.editAction(windowMenu, "toggleWrap")
            }

            FileMenuItem {
                iconName: "map"
                visible: EditorMetrics.minimapSupported
                checked: SettingsData.showMinimap
                text: I18n.tr("Minimap", "window menu item")
                onClicked: {
                    windowMenu.close();
                    SettingsData.showMinimap = !SettingsData.showMinimap;
                }
            }

            FileMenuItem {
                iconName: "fullscreen"
                checked: window.fullscreen
                text: I18n.tr("Full Screen", "window menu item")
                shortcutText: Shortcuts.hint("fullscreen")
                onClicked: window.menuAction(windowMenu, "fullscreen")
            }

            FileMenuItem {
                iconName: "view_agenda"
                checked: Documents.simple
                text: I18n.tr("Simple Mode", "window menu item")
                onClicked: {
                    windowMenu.close();
                    window.toggleSimple();
                }
            }

            FileMenuItem {
                iconName: "settings"
                text: I18n.tr("Settings", "window menu item")
                shortcutText: Shortcuts.hint("settings")
                onClicked: {
                    windowMenu.close();
                    window.settingsOpen = true;
                }
            }

            FileMenuDivider {
                visible: !header.visible
            }

            FileMenuItem {
                iconName: "minimize"
                visible: !header.visible && windowControls.canMinimize
                text: I18n.tr("Minimize", "window menu item")
                onClicked: {
                    windowMenu.close();
                    windowControls.tryMinimize();
                }
            }

            FileMenuItem {
                iconName: window.maximized ? "close_fullscreen" : "open_in_full"
                visible: !header.visible && windowControls.canMaximize
                text: window.maximized ? I18n.tr("Restore", "window menu item that unmaximizes the window") : I18n.tr("Maximize", "window menu item")
                onClicked: {
                    windowMenu.close();
                    windowControls.tryToggleMaximize();
                }
            }

            FileMenuItem {
                iconName: "close"
                visible: !header.visible
                text: I18n.tr("Close Window", "window menu item")
                onClicked: {
                    windowMenu.close();
                    window.closeRequested(false);
                }
            }

            FileMenuItem {
                iconName: "power_settings_new"
                text: I18n.tr("Quit", "window menu item")
                shortcutText: Shortcuts.hint("quit")
                onClicked: window.menuAction(windowMenu, "quit")
            }

            FileMenuDivider {
                visible: PluginService.commands.length > 0
            }

            Repeater {
                model: PluginService.commands

                FileMenuItem {
                    required property var modelData

                    iconName: modelData.icon || "extension"
                    text: modelData.title
                    shortcutText: modelData.shortcut || ""
                    onClicked: {
                        windowMenu.close();
                        modelData.run?.();
                    }
                }
            }
        }

        FileMenu {
            id: previewMenu

            width: window.menuWidth

            Repeater {
                model: window.previewModes

                FileMenuItem {
                    required property string modelData
                    required property int index

                    iconName: window.previewIcons[index]
                    checked: window.previewMode === modelData
                    text: window.previewLabels[index]
                    onClicked: {
                        previewMenu.close();
                        window.choosePreviewMode(modelData);
                    }
                }
            }
        }

        FileMenu {
            id: recentMenu

            width: window.menuWidth

            Repeater {
                model: SessionData.recentFiles.slice(0, window.recentLimit)

                FileMenuItem {
                    required property string modelData

                    iconName: "description"
                    text: AppPaths.baseName(modelData) + "  ·  " + AppPaths.shortenHome(AppPaths.dirName(modelData))
                    onClicked: {
                        recentMenu.close();
                        window.settingsOpen = false;
                        Documents.openPaths([modelData], 0, 0, true);
                    }
                }
            }

            FileMenuDivider {}

            FileMenuItem {
                iconName: "delete_sweep"
                text: I18n.tr("Clear Recent", "menu item that forgets the recent files")
                onClicked: {
                    recentMenu.close();
                    SessionData.clearRecent();
                }
            }
        }

        FileMenu {
            id: linesMenu

            width: window.menuWidth

            FileMenuItem {
                iconName: "content_copy"
                enabled: window.canEdit && window.canCall("duplicate")
                text: I18n.tr("Duplicate Line", "window menu item")
                shortcutText: Shortcuts.hint("duplicateLine")
                onClicked: window.editAction(linesMenu, "duplicate")
            }

            FileMenuItem {
                iconName: "backspace"
                enabled: window.canEdit && window.canCall("deleteLines")
                text: I18n.tr("Delete Line", "window menu item")
                shortcutText: Shortcuts.hint("deleteLine")
                onClicked: window.editAction(linesMenu, "deleteLines")
            }

            FileMenuItem {
                iconName: "arrow_upward"
                enabled: window.canEdit && window.canCall("moveLinesUp")
                text: I18n.tr("Move Lines Up", "window menu item")
                shortcutText: Shortcuts.hint("moveLinesUp")
                onClicked: window.editAction(linesMenu, "moveLinesUp")
            }

            FileMenuItem {
                iconName: "arrow_downward"
                enabled: window.canEdit && window.canCall("moveLinesDown")
                text: I18n.tr("Move Lines Down", "window menu item")
                shortcutText: Shortcuts.hint("moveLinesDown")
                onClicked: window.editAction(linesMenu, "moveLinesDown")
            }

            FileMenuItem {
                iconName: "select_all"
                enabled: window.hasEditor && window.canCall("selectLine")
                text: I18n.tr("Select Line", "window menu item")
                shortcutText: Shortcuts.hint("selectLine")
                onClicked: window.editAction(linesMenu, "selectLine")
            }

            FileMenuItem {
                iconName: "vertical_align_center"
                enabled: window.canEdit && window.canCall("joinLines")
                text: I18n.tr("Join Lines", "window menu item")
                shortcutText: Shortcuts.hint("joinLines")
                onClicked: window.editAction(linesMenu, "joinLines")
            }

            FileMenuItem {
                iconName: "sort"
                enabled: window.canEdit && window.canCall("sortLines")
                text: I18n.tr("Sort Lines", "window menu item")
                onClicked: window.editAction(linesMenu, "sortLines")
            }

            FileMenuDivider {}

            FileMenuItem {
                iconName: "text_fields"
                enabled: window.canEdit && window.canCall("upperCase")
                text: I18n.tr("UPPERCASE", "window menu item that changes the selection to upper case")
                onClicked: window.editAction(linesMenu, "upperCase")
            }

            FileMenuItem {
                iconName: "text_fields"
                enabled: window.canEdit && window.canCall("lowerCase")
                text: I18n.tr("lowercase", "window menu item that changes the selection to lower case")
                onClicked: window.editAction(linesMenu, "lowerCase")
            }

            FileMenuItem {
                iconName: "text_fields"
                enabled: window.canEdit && window.canCall("titleCase")
                text: I18n.tr("Title Case", "window menu item that capitalizes each word of the selection")
                onClicked: window.editAction(linesMenu, "titleCase")
            }
        }

        Toast {
            anchors.left: card.left
            anchors.right: card.right
            anchors.bottom: card.bottom
            anchors.bottomMargin: status.height
            height: Style.fieldHeightLarge + Style.spacingL * 2
            z: 1500
        }

        PromptDialog {
            id: prompt

            anchors.fill: parent
            z: 2000
        }

        InputDialog {
            id: inputDialog

            anchors.fill: parent
            z: 2000
        }
    }
}
