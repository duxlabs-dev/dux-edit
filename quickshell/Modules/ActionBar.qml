pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.DCommon.FileBrowser
import qs.DCommon.Widgets
import qs.Services

// Full-width toolbar under the tabs: files, history, word wrap, optional inline formatting tools, Markdown view and menu.
Rectangle {
    id: root

    property EditorDocument doc: null
    property bool canSave: false
    property bool formatShown: false
    property FloatingWindowControls windowControls: null
    // The split button's options as indexes into the preview lists: off, split or stack, full.
    property var previewSegments: []
    property int previewIndex: 0
    property var previewIcons: []
    property var previewLabels: []

    readonly property var pane: doc?.editor ?? null
    readonly property bool canEdit: pane !== null && !(doc?.readOnly ?? true)
    readonly property bool compact: width < Style.mediumBreakpoint
    readonly property bool narrow: width < Style.smallBreakpoint
    // Too narrow for the chooser: the window menu holds it instead.
    readonly property bool previewShown: (doc?.isMarkdown ?? false) && !narrow

    readonly property real sidePadding: Style.spacingL
    readonly property real toolSize: Style.buttonHeightS
    readonly property real toolGap: Style.spacingXS
    readonly property color activeToolColor: Style.floatingWindowTransparency < 1 || Style.floatingWindowForegroundAlpha < 1 ? Style.withAlpha(Style.onSurface, Style.stateLayerDrag) : Style.chipSurface
    readonly property real sepSlot: Style.spacingS + Style.dividerWidth + Style.spacingS
    readonly property int totalGroups: formatShown ? 6 : 3
    readonly property var groupSizes: [3, 2, 1, 4, 4, 3]
    readonly property real availableLeft: Math.max(0, width - sidePadding * 2 - rightRow.width - Style.spacingS)
    readonly property int visibleGroups: {
        let total = 0;
        for (let i = 0; i < totalGroups; i++)
            total += groupWidth(i);
        if (total <= availableLeft)
            return totalGroups;
        const limit = availableLeft - toolGap - toolSize;
        let used = 0;
        let fit = 0;
        for (let i = 0; i < totalGroups; i++) {
            const w = groupWidth(i);
            if (fit > 0 && used + w > limit)
                break;
            used += w;
            fit++;
        }
        return Math.max(1, fit);
    }
    readonly property bool overflowing: visibleGroups < totalGroups
    onOverflowingChanged: {
        if (!overflowing)
            overflowMenu.close();
    }

    signal actionRequested(string id)
    signal formatRequested(string kind)
    signal segmentChosen(int index)
    signal previewMenuRequested(Item button)
    signal windowMenuRequested(Item button)

    function groupWidth(index: int): real {
        const count = groupSizes[index];
        const buttons = count * toolSize + Math.max(0, count - 1) * toolGap;
        return index === 0 ? buttons : toolGap + sepSlot + toolGap + buttons;
    }

    function tip(label: string, id: string): string {
        const keys = id ? Shortcuts.hint(id) : "";
        if (keys === "")
            return label;
        return I18n.tr("%1 (%2)", "tooltip of a toolbar button; %1 is what it does, %2 its shortcut").arg(label).arg(keys);
    }

    function runOverflowAction(id: string) {
        overflowMenu.close();
        actionRequested(id);
    }

    function runOverflowFormat(kind: string) {
        overflowMenu.close();
        formatRequested(kind);
    }

    implicitHeight: Style.buttonHeightS + Style.spacingS * 2
    color: Style.foregroundColor(Style.cardSurface, true)
    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true

    MouseArea {
        anchors.fill: parent
        enabled: root.windowControls !== null
        onPressed: root.windowControls.tryStartMove()
        onDoubleClicked: root.windowControls.tryToggleMaximize()
    }

    component Tool: DIconButton {
        anchors.verticalCenter: parent?.verticalCenter
        buttonSize: root.toolSize
        width: buttonSize
        iconSize: Style.iconSizeMedium
        containerColor: root.activeToolColor
        contentColor: Style.onSurface
        focusPolicy: Qt.TabFocus
    }

    component Separator: Item {
        anchors.verticalCenter: parent?.verticalCenter
        width: root.sepSlot
        height: Style.iconSizeMedium

        Rectangle {
            anchors.centerIn: parent
            width: Style.dividerWidth
            height: parent.height
            color: Style.outlineVariant
            opacity: 0.6
        }
    }

    Row {
        id: leftRow

        anchors.left: parent.left
        anchors.leftMargin: root.sidePadding
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.toolGap
        LayoutMirroring.enabled: I18n.isRtl
        LayoutMirroring.childrenInherit: true

        // Group 0: Files
        Tool {
            iconName: "folder_open"
            tooltipText: root.tip(I18n.tr("Open", "toolbar button"), "open")
            onClicked: root.actionRequested("open")
        }

        Tool {
            iconName: "save"
            enabled: root.canSave
            tooltipText: root.tip(I18n.tr("Save", "toolbar button"), "save")
            onClicked: root.actionRequested("save")
        }

        Tool {
            iconName: "save_as"
            enabled: root.doc?.loaded ?? false
            tooltipText: root.tip(I18n.tr("Save As", "toolbar button"), "saveAs")
            onClicked: root.actionRequested("saveAs")
        }

        // Group 1: History
        Separator {
            visible: root.visibleGroups > 1
        }

        Tool {
            visible: root.visibleGroups > 1
            iconName: "undo"
            enabled: root.pane?.canUndo ?? false
            tooltipText: root.tip(I18n.tr("Undo", "toolbar button"), "undo")
            onClicked: root.actionRequested("undo")
        }

        Tool {
            visible: root.visibleGroups > 1
            iconName: "redo"
            enabled: root.pane?.canRedo ?? false
            tooltipText: root.tip(I18n.tr("Redo", "toolbar button"), "redo")
            onClicked: root.actionRequested("redo")
        }

        // Group 2: Wrap
        Separator {
            visible: root.visibleGroups > 2
        }

        Tool {
            readonly property bool wrapping: root.pane?.wrapping ?? false

            visible: root.visibleGroups > 2
            iconName: "wrap_text"
            enabled: typeof root.pane?.toggleWrap === "function"
            variant: wrapping ? "tonal" : "standard"
            tooltipText: root.tip(I18n.tr("Word Wrap", "toolbar button"), "toggleWrap")
            Accessible.checkable: true
            Accessible.checked: wrapping
            onClicked: root.actionRequested("toggleWrap")
        }

        // Group 3: Inline formatting
        Separator {
            visible: root.formatShown && root.visibleGroups > 3
        }

        Tool {
            visible: root.formatShown && root.visibleGroups > 3
            iconName: "format_bold"
            enabled: root.canEdit
            tooltipText: root.tip(I18n.tr("Bold", "formatting toolbar button"), "formatBold")
            onClicked: root.formatRequested("bold")
        }

        Tool {
            visible: root.formatShown && root.visibleGroups > 3
            iconName: "format_italic"
            enabled: root.canEdit
            tooltipText: root.tip(I18n.tr("Italic", "formatting toolbar button"), "formatItalic")
            onClicked: root.formatRequested("italic")
        }

        Tool {
            visible: root.formatShown && root.visibleGroups > 3
            iconName: "format_underlined"
            enabled: root.canEdit
            tooltipText: root.tip(I18n.tr("Underline", "formatting toolbar button"), "formatUnderline")
            onClicked: root.formatRequested("underline")
        }

        Tool {
            visible: root.formatShown && root.visibleGroups > 3
            iconName: "strikethrough_s"
            enabled: root.canEdit
            tooltipText: I18n.tr("Strikethrough", "formatting toolbar button")
            onClicked: root.formatRequested("strike")
        }

        // Group 4: Block formatting
        Separator {
            visible: root.formatShown && root.visibleGroups > 4
        }

        Tool {
            visible: root.formatShown && root.visibleGroups > 4
            iconName: "title"
            enabled: root.canEdit
            tooltipText: I18n.tr("Heading", "formatting toolbar button")
            onClicked: root.formatRequested("heading")
        }

        Tool {
            visible: root.formatShown && root.visibleGroups > 4
            iconName: "format_list_bulleted"
            enabled: root.canEdit
            tooltipText: I18n.tr("Bulleted list", "formatting toolbar button")
            onClicked: root.formatRequested("bullet")
        }

        Tool {
            visible: root.formatShown && root.visibleGroups > 4
            iconName: "format_list_numbered"
            enabled: root.canEdit
            tooltipText: I18n.tr("Numbered list", "formatting toolbar button")
            onClicked: root.formatRequested("number")
        }

        Tool {
            visible: root.formatShown && root.visibleGroups > 4
            iconName: "format_quote"
            enabled: root.canEdit
            tooltipText: I18n.tr("Quote", "formatting toolbar button")
            onClicked: root.formatRequested("quote")
        }

        // Group 5: Insert
        Separator {
            visible: root.formatShown && root.visibleGroups > 5
        }

        Tool {
            visible: root.formatShown && root.visibleGroups > 5
            iconName: "code"
            enabled: root.canEdit
            tooltipText: I18n.tr("Code", "formatting toolbar button")
            onClicked: root.formatRequested("code")
        }

        Tool {
            visible: root.formatShown && root.visibleGroups > 5
            iconName: "link"
            enabled: root.canEdit
            tooltipText: root.tip(I18n.tr("Link", "formatting toolbar button"), "formatLink")
            onClicked: root.formatRequested("link")
        }

        Tool {
            visible: root.formatShown && root.visibleGroups > 5
            iconName: "image"
            enabled: root.canEdit
            tooltipText: I18n.tr("Image", "formatting toolbar button")
            onClicked: root.formatRequested("image")
        }

        Tool {
            id: overflowButton

            visible: root.overflowing
            iconName: "more_horiz"
            tooltipText: I18n.tr("More Tools", "tooltip on the toolbar overflow button")
            onClicked: {
                const point = overflowButton.mapToItem(root, 0, overflowButton.height);
                const leftX = Math.max(Style.spacingS, Math.min(root.width - overflowMenu.width - Style.spacingS, point.x));
                overflowMenu.openAt(leftX, point.y);
            }
        }
    }

    Row {
        id: rightRow

        anchors.right: parent.right
        anchors.rightMargin: root.sidePadding
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.spacingXS
        LayoutMirroring.enabled: I18n.isRtl
        LayoutMirroring.childrenInherit: true

        DButtonGroup {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.previewShown && !root.compact
            size: "small"
            iconOnly: true
            minButtonWidth: Style.buttonHeightXS
            buttonPadding: Style.spacingS
            optionIconSize: Style.iconSizeMedium
            selectedColor: root.activeToolColor
            selectedContentColor: Style.onSurface
            unselectedColor: "transparent"
            unselectedContentColor: Style.onSurfaceVariant
            currentIndex: root.previewSegments.indexOf(root.previewIndex)
            model: root.previewSegments.map(index => ({
                        "icon": root.previewIcons[index],
                        "text": root.previewLabels[index]
                    }))
            onSelectionChanged: (index, selected) => {
                if (selected)
                    root.segmentChosen(index);
            }
        }

        Tool {
            id: previewButton

            visible: root.previewShown && root.compact
            iconName: root.previewIcons[root.previewIndex] ?? ""
            tooltipText: I18n.tr("Markdown View", "tooltip on the button choosing between the editor and the Markdown preview")
            onClicked: root.previewMenuRequested(previewButton)
        }

        Tool {
            id: menuButton

            iconName: "more_vert"
            tooltipText: I18n.tr("Menu", "tooltip on the window menu button")
            onClicked: root.windowMenuRequested(menuButton)
        }
    }

    AppMenu {
        id: overflowMenu

        width: Style.spacingXL * 11

        FileMenuItem {
            visible: root.visibleGroups <= 1
            iconName: "undo"
            enabled: root.pane?.canUndo ?? false
            text: I18n.tr("Undo", "toolbar button")
            shortcutText: Shortcuts.hint("undo")
            onClicked: root.runOverflowAction("undo")
        }

        FileMenuItem {
            visible: root.visibleGroups <= 1
            iconName: "redo"
            enabled: root.pane?.canRedo ?? false
            text: I18n.tr("Redo", "toolbar button")
            shortcutText: Shortcuts.hint("redo")
            onClicked: root.runOverflowAction("redo")
        }

        FileMenuDivider {
            visible: root.visibleGroups <= 1
        }

        FileMenuItem {
            visible: root.visibleGroups <= 2
            iconName: "wrap_text"
            enabled: typeof root.pane?.toggleWrap === "function"
            checked: root.pane?.wrapping ?? false
            text: I18n.tr("Word Wrap", "toolbar button")
            shortcutText: Shortcuts.hint("toggleWrap")
            onClicked: root.runOverflowAction("toggleWrap")
        }

        FileMenuDivider {
            visible: root.formatShown && root.visibleGroups <= 2
        }

        FileMenuItem {
            visible: root.formatShown && root.visibleGroups <= 3
            iconName: "format_bold"
            enabled: root.canEdit
            text: I18n.tr("Bold", "formatting toolbar button")
            shortcutText: Shortcuts.hint("formatBold")
            onClicked: root.runOverflowFormat("bold")
        }

        FileMenuItem {
            visible: root.formatShown && root.visibleGroups <= 3
            iconName: "format_italic"
            enabled: root.canEdit
            text: I18n.tr("Italic", "formatting toolbar button")
            shortcutText: Shortcuts.hint("formatItalic")
            onClicked: root.runOverflowFormat("italic")
        }

        FileMenuItem {
            visible: root.formatShown && root.visibleGroups <= 3
            iconName: "format_underlined"
            enabled: root.canEdit
            text: I18n.tr("Underline", "formatting toolbar button")
            shortcutText: Shortcuts.hint("formatUnderline")
            onClicked: root.runOverflowFormat("underline")
        }

        FileMenuItem {
            visible: root.formatShown && root.visibleGroups <= 3
            iconName: "strikethrough_s"
            enabled: root.canEdit
            text: I18n.tr("Strikethrough", "formatting toolbar button")
            onClicked: root.runOverflowFormat("strike")
        }

        FileMenuDivider {
            visible: root.formatShown && root.visibleGroups <= 3
        }

        FileMenuItem {
            visible: root.formatShown && root.visibleGroups <= 4
            iconName: "title"
            enabled: root.canEdit
            text: I18n.tr("Heading", "formatting toolbar button")
            onClicked: root.runOverflowFormat("heading")
        }

        FileMenuItem {
            visible: root.formatShown && root.visibleGroups <= 4
            iconName: "format_list_bulleted"
            enabled: root.canEdit
            text: I18n.tr("Bulleted list", "formatting toolbar button")
            onClicked: root.runOverflowFormat("bullet")
        }

        FileMenuItem {
            visible: root.formatShown && root.visibleGroups <= 4
            iconName: "format_list_numbered"
            enabled: root.canEdit
            text: I18n.tr("Numbered list", "formatting toolbar button")
            onClicked: root.runOverflowFormat("number")
        }

        FileMenuItem {
            visible: root.formatShown && root.visibleGroups <= 4
            iconName: "format_quote"
            enabled: root.canEdit
            text: I18n.tr("Quote", "formatting toolbar button")
            onClicked: root.runOverflowFormat("quote")
        }

        FileMenuDivider {
            visible: root.formatShown && root.visibleGroups <= 4
        }

        FileMenuItem {
            visible: root.formatShown && root.visibleGroups <= 5
            iconName: "code"
            enabled: root.canEdit
            text: I18n.tr("Code", "formatting toolbar button")
            onClicked: root.runOverflowFormat("code")
        }

        FileMenuItem {
            visible: root.formatShown && root.visibleGroups <= 5
            iconName: "link"
            enabled: root.canEdit
            text: I18n.tr("Link", "formatting toolbar button")
            shortcutText: Shortcuts.hint("formatLink")
            onClicked: root.runOverflowFormat("link")
        }

        FileMenuItem {
            visible: root.formatShown && root.visibleGroups <= 5
            iconName: "image"
            enabled: root.canEdit
            text: I18n.tr("Image", "formatting toolbar button")
            onClicked: root.runOverflowFormat("image")
        }
    }
}
