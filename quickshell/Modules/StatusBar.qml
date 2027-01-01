pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

CardSegment {
    id: root

    property EditorDocument doc: null
    property bool simple: false
    // Where the Properties sheet goes, so its scrim covers the whole window rather than the card.
    property Item sheetHost: parent

    readonly property bool hasDoc: doc !== null
    readonly property bool fileBacked: hasDoc && !doc.isDraft
    readonly property bool largeTier: hasDoc && doc.tier === "off" && ["size", "lines", "longLine"].includes(doc.tierReason)
    readonly property var pane: doc?.editor ?? null
    readonly property bool overwrite: pane?.overwrite === true
    readonly property string vimMode: pane?.vimMode ?? ""
    readonly property string vimLabel: {
        switch (vimMode) {
        case "normal":
            return I18n.tr("NORMAL", "status bar marker for the Vim normal mode; keep it short");
        case "visual":
            return I18n.tr("VISUAL", "status bar marker for the Vim visual mode; keep it short");
        case "visualLine":
            return I18n.tr("VISUAL LINE", "status bar marker for the Vim line visual mode; keep it short");
        case "insert":
            return I18n.tr("INSERT", "status bar marker for the Vim insert mode; keep it short");
        }
        return "";
    }
    readonly property bool compact: width < Style.smallBreakpoint
    readonly property bool narrow: width < Style.mediumBreakpoint
    readonly property bool readOnly: fileBacked && doc.loaded && (doc.readOnly || (!doc.writable && !doc.elevated))

    // Names as core/internal/textcodec.Canonical reports them.
    readonly property var encodings: [
        {
            "label": "UTF-8",
            "encoding": "utf-8",
            "bom": false
        },
        {
            "label": "UTF-8 BOM",
            "encoding": "utf-8",
            "bom": true
        },
        {
            "label": "UTF-16 LE",
            "encoding": "utf-16le",
            "bom": true
        },
        {
            "label": "UTF-16 BE",
            "encoding": "utf-16be",
            "bom": true
        },
        {
            "label": "ISO-8859-1",
            "encoding": "iso-8859-1",
            "bom": false
        },
        {
            "label": "Windows-1252",
            "encoding": "windows-1252",
            "bom": false
        },
        {
            "label": "ISO-8859-15",
            "encoding": "iso-8859-15",
            "bom": false
        },
        {
            "label": "Windows-1251",
            "encoding": "windows-1251",
            "bom": false
        },
        {
            "label": "KOI8-R",
            "encoding": "koi8-r",
            "bom": false
        },
        {
            "label": "Shift_JIS",
            "encoding": "shift_jis",
            "bom": false
        },
        {
            "label": "EUC-KR",
            "encoding": "euc-kr",
            "bom": false
        },
        {
            "label": "GBK",
            "encoding": "gbk",
            "bom": false
        },
        {
            "label": "Big5",
            "encoding": "big5",
            "bom": false
        }
    ]

    readonly property string encodingLabel: {
        if (!hasDoc)
            return "";
        const known = encodings.find(entry => entry.encoding === doc.encoding && (entry.bom === doc.bom || !entry.encoding.startsWith("utf-8")));
        return known ? known.label : doc.encoding.toUpperCase();
    }

    readonly property string saveState: {
        if (!hasDoc)
            return "";
        if (doc.saving)
            return I18n.tr("Saving…", "status bar save state");
        if (doc.dirty)
            return I18n.tr("Unsaved changes", "status bar save state");
        if (doc.isDraft)
            return "";
        return doc.autoSaved ? I18n.tr("Auto saved", "status bar save state") : I18n.tr("Saved", "status bar save state");
    }

    readonly property color saveColor: {
        if (!hasDoc || doc.saving)
            return Style.onSurfaceVariant;
        if (doc.dirty)
            return accentText("orange");
        return accentText(doc.autoSaved ? "blue" : "green");
    }

    readonly property string position: {
        if (!hasDoc)
            return "";
        if (compact)
            return I18n.tr("%1:%2", "short status bar cursor position; %1 is the line, %2 the column").arg(doc.cursorLine).arg(doc.cursorColumn);
        return I18n.tr("Ln %1, Col %2", "status bar cursor position").arg(doc.cursorLine).arg(doc.cursorColumn);
    }

    readonly property string counts: {
        if (!hasDoc)
            return "";
        const total = formatCount(doc.charCount);
        if (doc.selectionLength > 0 && compact)
            return I18n.tr("%1/%2 chars", "short status bar selected and total characters").arg(formatCount(doc.selectionLength)).arg(total);
        if (doc.selectionLength > 0)
            return I18n.tr("%1 of %2 characters", "status bar selected and total characters").arg(formatCount(doc.selectionLength)).arg(total);
        if (compact)
            return I18n.tr("%1 chars", "short status bar character count").arg(total);
        if (simple || narrow)
            return I18n.tr("%1 characters", "status bar character count").arg(total);
        return I18n.tr("%1 characters, %2 lines", "status bar document counts").arg(total).arg(formatCount(doc.lineCount));
    }

    readonly property string eolLabel: {
        if (!hasDoc)
            return "";
        if (doc.mixedEol && doc.pendingEol === "")
            return I18n.tr("Mixed", "status bar line endings when a file mixes them");
        return (doc.pendingEol || doc.eol).toUpperCase();
    }

    readonly property string summary: {
        if (!hasDoc)
            return "";
        const encoding = doc.encoding === "utf-8" && !doc.bom ? "" : encodingLabel;
        const eol = eolLabel === "LF" ? "" : eolLabel;
        return [encoding, eol, doc.lexer].filter(part => part !== "").join(" · ");
    }
    readonly property bool zoomed: SessionData.zoom !== SessionData.defaultZoom

    property bool propertiesOpen: false
    property real swapOpacity: 1

    function fadeSwap() {
        if (Style.reduceMotion || Style.motionOff)
            return;
        swapFade.restart();
    }

    function openProperties() {
        if (hasDoc)
            propertiesOpen = true;
    }

    // Accent fills are light in both modes; on a light surface the readable tone is the glyph.
    function accentText(name) {
        const accent = Style.accent(name);
        return Style.isLightMode ? accent.onContainer : accent.container;
    }

    function formatCount(value) {
        return Number(value).toLocaleString(Qt.locale(), "f", 0);
    }

    last: true
    implicitHeight: Style.buttonHeightXS + Style.spacingXS * 2
    onHasDocChanged: {
        if (!hasDoc)
            propertiesOpen = false;
    }
    onCompactChanged: fadeSwap()
    onNarrowChanged: fadeSwap()
    onSimpleChanged: fadeSwap()

    NumberAnimation {
        id: swapFade

        target: root
        property: "swapOpacity"
        from: 0
        to: 1
        duration: Style.motionMs(Style.expressiveDurations.expressiveEffects)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Style.expressiveCurves.expressiveEffects
    }

    component Chip: StyledButton {
        id: chip

        property alias label: chipText.text
        property alias tooltipText: layer.tooltipText
        property string iconName: ""
        property color contentColor: Style.onSurfaceVariant
        property bool dot: false
        readonly property real leadWidth: iconName !== "" ? Style.iconSizeSmall : (dot ? Style.spacingS : 0)
        readonly property real iconExtent: leadWidth > 0 ? leadWidth + (label !== "" ? Style.spacingXS : 0) : 0

        function showTooltip() {
            layer.showTooltip();
        }

        anchors.verticalCenter: parent?.verticalCenter
        implicitWidth: iconExtent + (label !== "" ? chipText.implicitWidth : 0) + Style.spacingS * 2
        implicitHeight: Style.buttonHeightXXS
        radius: Style.cornerRadiusS
        color: "transparent"
        focusPolicy: Qt.TabFocus
        Accessible.name: label !== "" ? label : (tooltipText ?? "")

        StateLayer {
            id: layer

            control: chip
            stateColor: chip.contentColor
            tooltipSide: "top"
        }

        FocusRing {
            visible: chip.visualFocus
        }

        Row {
            anchors.centerIn: parent
            spacing: Style.spacingXS

            StatusDot {
                visible: chip.dot
                color: chip.contentColor
            }

            DIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: chip.iconName !== ""
                name: chip.iconName
                size: Style.iconSizeSmall
                color: chip.contentColor
            }

            StyledText {
                id: chipText

                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                width: Math.min(implicitWidth, Math.max(0, chip.width - chip.iconExtent - Style.spacingS * 2))
                elide: Text.ElideMiddle
                wrapMode: Text.NoWrap
                color: chip.contentColor
                font.pixelSize: Style.fontSizeSmall
            }
        }
    }

    component StatusDot: Rectangle {
        anchors.verticalCenter: parent?.verticalCenter
        width: Style.spacingS
        height: Style.spacingS
        radius: height / 2
    }

    component Info: StyledText {
        anchors.verticalCenter: parent?.verticalCenter
        color: Style.onSurfaceVariant
        font.pixelSize: Style.fontSizeSmall
        leftPadding: Style.spacingS
        rightPadding: Style.spacingS
    }

    Row {
        id: left

        anchors.left: parent.left
        anchors.leftMargin: Style.spacingS
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        spacing: Style.spacingXXS
        visible: root.hasDoc
        opacity: root.swapOpacity

        Chip {
            id: countsChip

            readonly property string defaultTooltip: I18n.tr("Count Words", "tooltip on the status bar counts")

            width: Math.min(implicitWidth, Math.max(0, root.width - Style.spacingS * 2 - left.spacing - notices.width - right.width - propertiesButton.iconOnlyWidth - Style.spacingXXS * 2))
            label: root.counts
            tooltipText: defaultTooltip
            onHoveredChanged: {
                if (!hovered)
                    tooltipText = defaultTooltip;
            }
            onClicked: {
                const pane = root.pane;
                if (typeof pane?.wordCount !== "function")
                    return;
                const words = pane.wordCount();
                tooltipText = words === 1 ? I18n.tr("1 word", "status bar word count") : I18n.tr("%1 words", "status bar word count; %1 is a number").arg(root.formatCount(words));
                showTooltip();
            }
        }

        Row {
            id: notices

            anchors.top: parent.top
            anchors.bottom: parent.bottom
            spacing: Style.spacingXXS

            Row {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.saveState !== "" && !root.compact
                leftPadding: Style.spacingS
                spacing: Style.spacingXS

                StatusDot {
                    color: root.saveColor
                }

                Info {
                    text: root.saveState
                    color: root.saveColor
                    leftPadding: 0
                }
            }

            Chip {
                visible: root.saveState !== "" && root.compact
                dot: true
                contentColor: root.saveColor
                tooltipText: root.saveState
            }

            Info {
                visible: root.vimMode !== ""
                text: [root.vimLabel, root.pane?.vimPending ?? ""].join(" ").trim()
                color: root.vimMode === "insert" ? Style.onSurfaceVariant : Style.primary
            }

            Info {
                visible: root.overwrite
                text: I18n.tr("OVR", "status bar marker for overwrite mode; keep it short")
            }

            Chip {
                visible: root.readOnly
                label: root.doc?.readOnly ? I18n.tr("Read-Only", "status bar state of a document that cannot be edited as it is") : I18n.tr("Not Writable", "status bar state of a file the user may not write")
                contentColor: Style.primary
                tooltipText: I18n.tr("Show Why", "tooltip on the status bar read-only state")
                onClicked: root.doc.readOnlyNoticeDismissed = false
            }

            Info {
                visible: root.largeTier && !root.simple && !root.narrow
                text: I18n.tr("Highlighting off for large files", "status bar notice")
            }

            Chip {
                visible: root.largeTier && !root.simple
                label: I18n.tr("Highlight Anyway", "status bar button that highlights a large file")
                contentColor: Style.primary
                tooltipText: root.narrow ? I18n.tr("Highlighting off for large files", "status bar notice") : null
                onClicked: Highlight.setLexer(root.doc, root.doc.lexerOverride, true)
            }
        }
    }

    Row {
        id: right

        anchors.right: propertiesButton.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        spacing: Style.spacingXXS
        visible: root.hasDoc
        opacity: root.swapOpacity

        Repeater {
            model: root.simple ? [] : PluginService.statusItems

            Loader {
                required property var modelData

                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: modelData.component
            }
        }

        Info {
            text: root.position
        }

        Chip {
            id: zoomChip

            visible: root.zoomed || !root.compact || zoomMenu.visible
            label: I18n.tr("%1%", "status bar zoom level; %1 is a number").arg(SessionData.zoom)
            contentColor: root.zoomed ? Style.primary : Style.onSurfaceVariant
            tooltipText: I18n.tr("Zoom", "zoom popup field and status bar tooltip")
            onClicked: zoomMenu.openPopup()

            ZoomMenu {
                id: zoomMenu

                x: (zoomChip.width - width) / 2
                y: -height - Style.spacingS
            }
        }
    }

    Chip {
        id: propertiesButton

        readonly property real iconOnlyWidth: Style.iconSizeSmall + Style.spacingS * 2

        anchors.right: parent.right
        anchors.rightMargin: Style.spacingS
        width: Math.min(implicitWidth, Math.max(iconOnlyWidth, root.width - left.width - right.width - Style.spacingS * 2 - Style.spacingXXS * 2))
        visible: root.hasDoc
        opacity: root.swapOpacity
        iconName: "info"
        label: root.simple || root.compact ? "" : root.summary
        tooltipText: I18n.tr("Properties", "tooltip on the status bar button that opens the document properties")
        onClicked: root.openProperties()
    }

    Loader {
        id: sheetLoader

        readonly property PropertiesSheet sheet: item as PropertiesSheet

        active: root.propertiesOpen || (sheet?.active ?? false)
        // Opened after creation so the sheet slides in instead of starting open.
        onLoaded: sheet.opened = Qt.binding(() => root.propertiesOpen)

        sourceComponent: PropertiesSheet {
            parent: root.sheetHost
            z: 1000
            doc: root.doc
            encodings: root.encodings
            encodingLabel: root.encodingLabel
            onDismissRequested: root.propertiesOpen = false
            onPathCopied: {
                root.propertiesOpen = false;
                ToastService.showInfo(I18n.tr("Path copied", "notice after copying a file path"));
            }
        }
    }
}
