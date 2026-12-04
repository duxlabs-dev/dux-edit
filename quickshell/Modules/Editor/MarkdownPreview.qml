pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Common
import qs.DCommon.FileBrowser
import qs.DCommon.Widgets
import qs.Services
import "../../Common/SyntaxPalette.js" as SyntaxPalette

// Coalesce renders; request again if the document changed while one was in flight.
Item {
    id: root

    required property var doc

    property string html: ""
    property string message: ""
    property bool rendering: false
    property bool stale: true
    // The rich text relays out in full on a width change, so it follows the width once a resize settles.
    property real layoutWidth: 0

    readonly property bool shown: visible
    readonly property var paletteNames: Highlight.paletteNames
    readonly property string codeBackground: SyntaxPalette.toHex(Style.surfaceLadder.chip)
    readonly property string linkColor: SyntaxPalette.toHex(Style.primary)
    readonly property string directory: root.doc.path.substring(0, root.doc.path.lastIndexOf("/"))
    // Each render lays the whole preview out on the UI thread, so larger documents wait longer.
    readonly property int renderDelay: EditorMetrics.previewDelay * Math.max(1, Math.min(8, Math.ceil(root.doc.charCount / 16384)))

    function documentEdited() {
        stale = true;
        if (shown)
            renderTimer.restart();
    }

    function restyle() {
        if (html !== "")
            documentEdited();
    }

    function render() {
        if (!shown || rendering)
            return;
        stale = false;
        rendering = true;
        const doc = root.doc;
        const version = doc.version;
        Markdown.render(doc, paletteNames, codeBackground, linkColor, result => {
            // The preview may be gone, or showing another document, by the time the answer arrives.
            if (root.doc !== doc)
                return;
            root.rendering = false;
            root.apply(result);
            if (doc.version !== version)
                root.stale = true;
            if (root.stale && !renderTimer.running)
                root.render();
        });
    }

    function apply(result) {
        if (result.ok === true) {
            if (html !== result.html)
                html = result.html;
            message = "";
            return;
        }
        switch (result.code) {
        case "TOOLARGE":
            html = "";
            message = I18n.tr("This document is too large to preview", "markdown preview");
            return;
        case "DESYNC":
            return;
        }
        html = "";
        message = I18n.tr("The preview is not available", "markdown preview, rendering failed");
    }

    function openLink(link) {
        if (link.startsWith("task:")) {
            // The line number is from the text that was rendered; after an edit it may name another task.
            if (!stale && !rendering)
                root.doc.editor?.toggleTask(parseInt(link.substring(5)));
            return;
        }
        if (/^(https?|mailto):/i.test(link)) {
            Qt.openUrlExternally(link);
            return;
        }
        Documents.openMarkdownLink(link, directory);
    }

    function copyHtml() {
        Quickshell.clipboardText = html;
        ToastService.showInfo(I18n.tr("HTML copied", "toast after copying the preview HTML"));
    }

    function openMenu(x, y) {
        const point = previewText.mapToItem(root, x, y);
        menu.openAt(point.x, point.y);
    }

    onShownChanged: {
        if (shown && stale)
            render();
    }
    onPaletteNamesChanged: restyle()
    onCodeBackgroundChanged: restyle()
    onLinkColorChanged: restyle()
    Component.onCompleted: {
        layoutWidth = flickable.width;
        render();
    }

    Timer {
        id: renderTimer
        interval: root.renderDelay
        onTriggered: root.render()
    }

    Timer {
        id: resizeTimer
        interval: Timing.settleShort
        onTriggered: root.layoutWidth = flickable.width
    }

    StyledText {
        anchors.centerIn: parent
        width: parent.width - Style.spacingXL * 2
        visible: root.message !== ""
        text: root.message
        color: Style.onSurfaceVariant
        horizontalAlignment: Text.AlignHCenter
    }

    DFlickable {
        id: flickable

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        clip: true
        fadeSideInset: EditorMetrics.cardRadius
        visible: root.message === ""
        contentWidth: width
        contentHeight: previewText.height

        onWidthChanged: {
            if (root.layoutWidth > 0) {
                resizeTimer.restart();
                return;
            }
            root.layoutWidth = width;
        }

        TextEdit {
            id: previewText

            width: root.layoutWidth
            padding: EditorMetrics.padding
            readOnly: true
            selectByMouse: true
            persistentSelection: true
            textFormat: TextEdit.RichText
            wrapMode: TextEdit.Wrap
            text: root.html
            baseUrl: root.directory !== "" ? "file://" + encodeURI(root.directory) + "/" : ""
            color: Style.onSurface
            selectionColor: Style.primary
            selectedTextColor: Style.onPrimary
            font.family: Style.fontFamily
            font.pixelSize: SettingsData.fontSize
            onLinkActivated: link => root.openLink(link)

            HoverHandler {
                cursorShape: previewText.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.IBeamCursor
            }

            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: eventPoint => root.openMenu(eventPoint.position.x, eventPoint.position.y)
            }
        }
    }

    FileMenu {
        id: menu

        readonly property bool hasSelection: previewText.selectionEnd > previewText.selectionStart

        FileMenuItem {
            iconName: "content_copy"
            text: I18n.tr("Copy", "edit menu action")
            enabled: menu.hasSelection
            onClicked: {
                menu.close();
                previewText.copy();
            }
        }

        FileMenuItem {
            iconName: "code"
            text: I18n.tr("Copy HTML", "markdown preview context menu action")
            enabled: root.html !== ""
            onClicked: {
                menu.close();
                root.copyHtml();
            }
        }

        FileMenuDivider {}

        FileMenuItem {
            iconName: "select_all"
            text: I18n.tr("Select All", "edit menu action")
            enabled: previewText.length > 0
            onClicked: {
                menu.close();
                previewText.forceActiveFocus();
                previewText.selectAll();
            }
        }
    }
}
