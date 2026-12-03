pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

// The row under the tabs: undo, files and wrap, then the Markdown view, recent files and the window menu.
CardSegment {
    id: root

    property EditorDocument doc: null
    property bool canSave: false
    // The split button's options as indexes into the preview lists: off, split or stack, full.
    property var previewSegments: []
    property int previewIndex: 0
    property var previewIcons: []
    property var previewLabels: []

    readonly property var pane: doc?.editor ?? null
    readonly property bool compact: width < Style.mediumBreakpoint
    readonly property bool narrow: width < Style.smallBreakpoint
    // Too narrow for the chooser: the window menu holds it instead.
    readonly property bool previewShown: (doc?.isMarkdown ?? false) && !narrow

    signal actionRequested(string id)
    signal segmentChosen(int index)
    signal previewMenuRequested(Item button)
    signal recentMenuRequested(Item button)
    signal windowMenuRequested(Item button)

    function tip(label: string, id: string): string {
        const keys = Shortcuts.hint(id);
        if (keys === "")
            return label;
        return I18n.tr("%1 (%2)", "tooltip of a toolbar button; %1 is what it does, %2 its shortcut").arg(label).arg(keys);
    }

    first: true
    implicitHeight: Style.buttonHeightXS + Style.spacingXS * 2

    component Tool: DIconButton {
        anchors.verticalCenter: parent?.verticalCenter
        buttonSize: Style.buttonHeightXS
        width: buttonSize
        iconSize: Style.iconSizeMedium
        containerColor: Style.chipSurface
        contentColor: Style.onSurface
        focusPolicy: Qt.TabFocus
    }

    component Separator: Rectangle {
        anchors.verticalCenter: parent?.verticalCenter
        width: Style.dividerWidth
        height: Style.iconSizeMedium
        color: Style.outlineVariant
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: Style.spacingS
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.spacingXS
        LayoutMirroring.enabled: I18n.isRtl
        LayoutMirroring.childrenInherit: true

        Tool {
            iconName: "undo"
            enabled: root.pane?.canUndo ?? false
            tooltipText: root.tip(I18n.tr("Undo", "toolbar button"), "undo")
            onClicked: root.actionRequested("undo")
        }

        Tool {
            iconName: "redo"
            enabled: root.pane?.canRedo ?? false
            tooltipText: root.tip(I18n.tr("Redo", "toolbar button"), "redo")
            onClicked: root.actionRequested("redo")
        }

        Separator {}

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

        Separator {}

        Tool {
            readonly property bool wrapping: root.pane?.wrapping ?? false

            iconName: "wrap_text"
            enabled: typeof root.pane?.toggleWrap === "function"
            variant: wrapping ? "tonal" : "standard"
            tooltipText: root.tip(I18n.tr("Word Wrap", "toolbar button"), "toggleWrap")
            Accessible.checkable: true
            Accessible.checked: wrapping
            onClicked: root.actionRequested("toggleWrap")
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: Style.spacingS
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
            selectedColor: Style.chipSurface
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
            id: recentButton

            iconName: "history"
            enabled: SessionData.recentFiles.length > 0
            tooltipText: I18n.tr("Open Recent", "toolbar button")
            onClicked: root.recentMenuRequested(recentButton)
        }

        Tool {
            id: menuButton

            iconName: "more_vert"
            tooltipText: I18n.tr("Menu", "tooltip on the window menu button")
            onClicked: root.windowMenuRequested(menuButton)
        }
    }
}
