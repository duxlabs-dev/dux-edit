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
    readonly property bool formatOpen: formatShown && !SettingsData.formatToolbarCollapsed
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
    // The same alpha reads much stronger on a dark bar.
    readonly property color activeToolColor: Style.isLightMode ? Style.surfaceVariantAlpha : Style.surfaceLight
    readonly property real sepSlot: Style.spacingS + Style.dividerWidth + Style.spacingS
    readonly property int totalGroups: formatOpen ? 6 : 3
    readonly property var groupSizes: [3, 2, 1, 4, 4, 3]
    // The separator and chevron around the formatting tools.
    readonly property real collapseRoom: formatShown ? toolGap + sepSlot + toolGap + toolGap + toolSize : 0
    readonly property real availableLeft: Math.max(0, width - sidePadding * 2 - rightRow.width - Style.spacingS - collapseRoom)
    readonly property int visibleGroups: fitGroups(totalGroups)
    // Laid out as if open, so the tools don't reflow while they fold.
    readonly property int formatGroups: fitGroups(formatShown ? 6 : 3)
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

    function fitGroups(count: int): int {
        let total = 0;
        for (let i = 0; i < count; i++)
            total += groupWidth(i);
        if (total <= availableLeft)
            return count;
        const limit = availableLeft - toolGap - toolSize;
        let used = 0;
        let fit = 0;
        for (let i = 0; i < count; i++) {
            const w = groupWidth(i);
            if (fit > 0 && used + w > limit)
                break;
            used += w;
            fit++;
        }
        return Math.max(1, fit);
    }

    function groupWidth(index: int): real {
        const count = groupSizes[index];
        const buttons = count * toolSize + Math.max(0, count - 1) * toolGap;
        return index === 0 || index === 3 ? buttons : toolGap + sepSlot + toolGap + buttons;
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
        property bool active: false

        anchors.verticalCenter: parent?.verticalCenter
        buttonSize: root.toolSize
        width: buttonSize
        iconSize: Style.iconSizeMedium
        variant: active ? "tonal" : "standard"
        containerColor: root.activeToolColor
        contentColor: Style.onSurface
        focusPolicy: Qt.TabFocus
    }

    component FormatTool: Tool {
        enabled: root.canEdit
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
            active: wrapping
            tooltipText: root.tip(I18n.tr("Word Wrap", "toolbar button"), "toggleWrap")
            Accessible.checkable: true
            Accessible.checked: wrapping
            onClicked: root.actionRequested("toggleWrap")
        }

        // Groups 3 to 5: formatting
        Separator {
            visible: root.formatShown && root.visibleGroups > 2
        }

        Tool {
            readonly property bool pointsBack: root.formatOpen !== root.LayoutMirroring.enabled

            visible: root.formatShown && root.visibleGroups > 2
            iconName: pointsBack ? "chevron_left" : "chevron_right"
            tooltipText: root.formatOpen ? I18n.tr("Hide Formatting Tools", "tooltip on the toolbar chevron that folds the formatting buttons away") : I18n.tr("Show Formatting Tools", "tooltip on the toolbar chevron that unfolds the formatting buttons")
            Accessible.checkable: true
            Accessible.checked: root.formatOpen
            onClicked: SettingsData.formatToolbarCollapsed = root.formatOpen
        }

        Item {
            id: formatSlot

            property real reveal: root.formatOpen ? 1 : 0

            anchors.verticalCenter: parent.verticalCenter
            width: Math.round(formatTools.width * reveal)
            height: formatTools.height
            // Hidden once folded so it leaves the tab chain and the row spacing.
            visible: root.formatShown && root.visibleGroups > 2 && reveal > 0
            clip: true

            Behavior on reveal {
                enabled: !Style.reduceMotion && !Style.motionOff

                DAnim {
                    duration: Style.expressiveDurations.expressiveDefaultSpatial
                    easing.bezierCurve: Style.expressiveCurves.expressiveDefaultSpatial
                }
            }

            Row {
                id: formatTools

                x: root.LayoutMirroring.enabled ? formatSlot.width - width : 0
                spacing: root.toolGap
                opacity: Math.min(1, formatSlot.reveal)

                FormatTool {
                    visible: root.formatGroups > 3
                    iconName: "format_bold"
                    tooltipText: root.tip(I18n.tr("Bold", "formatting toolbar button"), "formatBold")
                    onClicked: root.formatRequested("bold")
                }

                FormatTool {
                    visible: root.formatGroups > 3
                    iconName: "format_italic"
                    tooltipText: root.tip(I18n.tr("Italic", "formatting toolbar button"), "formatItalic")
                    onClicked: root.formatRequested("italic")
                }

                FormatTool {
                    visible: root.formatGroups > 3
                    iconName: "format_underlined"
                    tooltipText: root.tip(I18n.tr("Underline", "formatting toolbar button"), "formatUnderline")
                    onClicked: root.formatRequested("underline")
                }

                FormatTool {
                    visible: root.formatGroups > 3
                    iconName: "strikethrough_s"
                    tooltipText: I18n.tr("Strikethrough", "formatting toolbar button")
                    onClicked: root.formatRequested("strike")
                }

                Separator {
                    visible: root.formatGroups > 4
                }

                FormatTool {
                    visible: root.formatGroups > 4
                    iconName: "title"
                    tooltipText: I18n.tr("Heading", "formatting toolbar button")
                    onClicked: root.formatRequested("heading")
                }

                FormatTool {
                    visible: root.formatGroups > 4
                    iconName: "format_list_bulleted"
                    tooltipText: I18n.tr("Bulleted list", "formatting toolbar button")
                    onClicked: root.formatRequested("bullet")
                }

                FormatTool {
                    visible: root.formatGroups > 4
                    iconName: "format_list_numbered"
                    tooltipText: I18n.tr("Numbered list", "formatting toolbar button")
                    onClicked: root.formatRequested("number")
                }

                FormatTool {
                    visible: root.formatGroups > 4
                    iconName: "format_quote"
                    tooltipText: I18n.tr("Quote", "formatting toolbar button")
                    onClicked: root.formatRequested("quote")
                }

                Separator {
                    visible: root.formatGroups > 5
                }

                FormatTool {
                    visible: root.formatGroups > 5
                    iconName: "code"
                    tooltipText: I18n.tr("Code", "formatting toolbar button")
                    onClicked: root.formatRequested("code")
                }

                FormatTool {
                    visible: root.formatGroups > 5
                    iconName: "link"
                    tooltipText: root.tip(I18n.tr("Link", "formatting toolbar button"), "formatLink")
                    onClicked: root.formatRequested("link")
                }

                FormatTool {
                    visible: root.formatGroups > 5
                    iconName: "image"
                    tooltipText: I18n.tr("Image", "formatting toolbar button")
                    onClicked: root.formatRequested("image")
                }
            }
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

        Row {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.previewShown && !root.compact
            spacing: root.toolGap

            Repeater {
                model: root.previewSegments

                Tool {
                    required property int modelData
                    required property int index

                    iconName: root.previewIcons[modelData] ?? ""
                    tooltipText: root.previewLabels[modelData] ?? ""
                    active: root.previewIndex === modelData
                    Accessible.role: Accessible.RadioButton
                    Accessible.checkable: true
                    Accessible.checked: active
                    onClicked: root.segmentChosen(index)
                }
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
            visible: root.formatOpen && root.visibleGroups <= 2
        }

        FileMenuItem {
            visible: root.formatOpen && root.visibleGroups <= 3
            iconName: "format_bold"
            enabled: root.canEdit
            text: I18n.tr("Bold", "formatting toolbar button")
            shortcutText: Shortcuts.hint("formatBold")
            onClicked: root.runOverflowFormat("bold")
        }

        FileMenuItem {
            visible: root.formatOpen && root.visibleGroups <= 3
            iconName: "format_italic"
            enabled: root.canEdit
            text: I18n.tr("Italic", "formatting toolbar button")
            shortcutText: Shortcuts.hint("formatItalic")
            onClicked: root.runOverflowFormat("italic")
        }

        FileMenuItem {
            visible: root.formatOpen && root.visibleGroups <= 3
            iconName: "format_underlined"
            enabled: root.canEdit
            text: I18n.tr("Underline", "formatting toolbar button")
            shortcutText: Shortcuts.hint("formatUnderline")
            onClicked: root.runOverflowFormat("underline")
        }

        FileMenuItem {
            visible: root.formatOpen && root.visibleGroups <= 3
            iconName: "strikethrough_s"
            enabled: root.canEdit
            text: I18n.tr("Strikethrough", "formatting toolbar button")
            onClicked: root.runOverflowFormat("strike")
        }

        FileMenuDivider {
            visible: root.formatOpen && root.visibleGroups <= 3
        }

        FileMenuItem {
            visible: root.formatOpen && root.visibleGroups <= 4
            iconName: "title"
            enabled: root.canEdit
            text: I18n.tr("Heading", "formatting toolbar button")
            onClicked: root.runOverflowFormat("heading")
        }

        FileMenuItem {
            visible: root.formatOpen && root.visibleGroups <= 4
            iconName: "format_list_bulleted"
            enabled: root.canEdit
            text: I18n.tr("Bulleted list", "formatting toolbar button")
            onClicked: root.runOverflowFormat("bullet")
        }

        FileMenuItem {
            visible: root.formatOpen && root.visibleGroups <= 4
            iconName: "format_list_numbered"
            enabled: root.canEdit
            text: I18n.tr("Numbered list", "formatting toolbar button")
            onClicked: root.runOverflowFormat("number")
        }

        FileMenuItem {
            visible: root.formatOpen && root.visibleGroups <= 4
            iconName: "format_quote"
            enabled: root.canEdit
            text: I18n.tr("Quote", "formatting toolbar button")
            onClicked: root.runOverflowFormat("quote")
        }

        FileMenuDivider {
            visible: root.formatOpen && root.visibleGroups <= 4
        }

        FileMenuItem {
            visible: root.formatOpen && root.visibleGroups <= 5
            iconName: "code"
            enabled: root.canEdit
            text: I18n.tr("Code", "formatting toolbar button")
            onClicked: root.runOverflowFormat("code")
        }

        FileMenuItem {
            visible: root.formatOpen && root.visibleGroups <= 5
            iconName: "link"
            enabled: root.canEdit
            text: I18n.tr("Link", "formatting toolbar button")
            shortcutText: Shortcuts.hint("formatLink")
            onClicked: root.runOverflowFormat("link")
        }

        FileMenuItem {
            visible: root.formatOpen && root.visibleGroups <= 5
            iconName: "image"
            enabled: root.canEdit
            text: I18n.tr("Image", "formatting toolbar button")
            onClicked: root.runOverflowFormat("image")
        }
    }
}
