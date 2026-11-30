pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Modules.Settings
import qs.Services

// The current document's encoding, line endings, language and file, opened from the status bar.
DBottomSheet {
    id: root

    property EditorDocument doc: null
    property var encodings: []
    property string encodingLabel: ""

    readonly property bool hasDoc: doc !== null
    readonly property bool fileBacked: hasDoc && !doc.isDraft
    readonly property bool fileLoaded: fileBacked && doc.loaded
    readonly property bool unwritable: fileLoaded && !doc.writable && !doc.elevated
    readonly property bool lossy: fileLoaded && doc.readOnly && !unwritable
    readonly property bool spellShown: Spell.available && SettingsData.spellcheckEnabled
    readonly property color rowColor: Style.chipSurface

    signal pathCopied

    function pickEncoding(reopen, anchor) {
        encodingPicker.reopen = reopen;
        encodingPicker.popupAnchorItem = anchor;
        encodingPicker.focusReturnTarget = anchor;
        encodingPicker.currentValue = root.encodingLabel;
        encodingPicker.openDropdownMenu();
    }

    title: I18n.tr("Properties", "title of the document properties sheet")
    onOpenedChanged: {
        if (!opened)
            return;
        Highlight.loadLexers();
        if (spellShown)
            Spell.loadLanguages();
    }

    SettingsCard {
        width: parent.width

        SettingsRow {
            title: I18n.tr("Encoding", "properties sheet row")
            subtitle: root.encodingLabel
            rowColor: root.rowColor

            body: Flow {
                width: parent?.width ?? 0
                spacing: Style.spacingS

                DButton {
                    id: reopenButton

                    enabled: root.fileBacked
                    variant: "tonal"
                    buttonHeight: Style.buttonHeightXS
                    maximumWidth: parent.width
                    iconName: "refresh"
                    text: I18n.tr("Reopen With…", "properties sheet button that reopens the file in another encoding")
                    tooltipText: I18n.tr("Reopen with Encoding", "status bar encoding menu section")
                    onClicked: root.pickEncoding(true, reopenButton)
                }

                DButton {
                    id: saveButton

                    variant: "tonal"
                    buttonHeight: Style.buttonHeightXS
                    maximumWidth: parent.width
                    iconName: "save"
                    text: I18n.tr("Save With…", "properties sheet button that saves the file in another encoding")
                    tooltipText: I18n.tr("Save with Encoding", "status bar encoding menu section")
                    onClicked: root.pickEncoding(false, saveButton)
                }
            }
        }

        SettingsDropdownRow {
            text: I18n.tr("Line Endings", "properties sheet row")
            description: {
                if (!root.hasDoc)
                    return "";
                if (root.doc.pendingEol !== "")
                    return I18n.tr("Converts on the next save", "properties sheet note under line endings picked for an unsaved document");
                if (root.doc.mixedEol)
                    return I18n.tr("This file mixes line endings", "properties sheet note under line endings");
                return "";
            }
            rowColor: root.rowColor
            currentValue: root.hasDoc ? (root.doc.pendingEol || root.doc.eol) : ""
            options: ["LF", "CRLF", "CR"]
            optionValues: ["lf", "crlf", "cr"]
            onValueChanged: value => Documents.setLineEnding(root.doc, value)
        }

        SettingsDropdownRow {
            text: I18n.tr("Language Mode", "properties sheet row")
            description: root.hasDoc && root.doc.lexerOverride === "" ? I18n.tr("Detected: %1", "properties sheet note under an automatic language mode; %1 is a language").arg(root.doc.lexer) : ""
            rowColor: root.rowColor
            enableFuzzySearch: true
            currentValue: root.doc?.lexerOverride || "auto"
            options: [I18n.tr("Auto", "language picker entry that detects the language")].concat(Highlight.lexers.map(lexer => lexer.name))
            optionValues: ["auto"].concat(Highlight.lexers.map(lexer => lexer.name))
            onValueChanged: value => {
                const name = value === "auto" ? "" : value;
                root.doc.lexerOverride = name;
                Highlight.setLexer(root.doc, name, false);
                Documents.storeSession();
            }
        }

        SettingsDropdownRow {
            visible: root.spellShown
            text: I18n.tr("Spellcheck Language", "tooltip on the status bar spellcheck language")
            description: SettingsData.spellcheckLanguage === "auto" ? Spell.language : ""
            rowColor: root.rowColor
            enableFuzzySearch: true
            currentValue: SettingsData.spellcheckLanguage
            options: [I18n.tr("Auto", "spellcheck language entry that follows the system locale")].concat(Spell.languages.map(language => language.code))
            optionValues: ["auto"].concat(Spell.languages.map(language => language.code))
            onValueChanged: value => SettingsData.spellcheckLanguage = value
        }

        SettingsRow {
            visible: root.fileBacked
            title: I18n.tr("Location", "properties sheet row showing the file path")
            rowColor: root.rowColor

            DActionButton {
                iconName: "content_copy"
                tooltipText: I18n.tr("Copy Path", "tooltip on the status bar path")
                onClicked: {
                    Quickshell.clipboardText = root.doc.path;
                    root.pathCopied();
                }
            }

            body: StyledText {
                width: parent?.width ?? 0
                text: root.fileBacked ? AppPaths.shortenHome(root.doc.path) : ""
                wrapMode: Text.WrapAnywhere
                color: Style.surfaceVariantText
                font.pixelSize: Style.fontSizeSmall
                horizontalAlignment: Text.AlignLeft
            }
        }

        SettingsRow {
            visible: root.unwritable || root.lossy
            iconName: "lock"
            title: root.unwritable ? I18n.tr("Not Writable", "status bar state of a file the user may not write") : I18n.tr("Read-Only", "status bar state of a document that cannot be edited as it is")
            subtitle: root.unwritable ? I18n.tr("You do not have permission to change this file.", "banner message for a file the user cannot write") : I18n.tr("Read-only: this file's encoding cannot write some of its bytes back. Save it as UTF-8 to edit it.", "banner message for a file opened read-only because of its encoding")
            rowColor: root.rowColor
        }
    }

    DDropdown {
        id: encodingPicker

        property bool reopen: false

        showTrigger: false
        options: root.encodings.map(entry => entry.label)
        onValueChanged: value => {
            const entry = root.encodings.find(candidate => candidate.label === value);
            if (!entry)
                return;
            if (reopen) {
                Documents.reopenWithEncoding(root.doc, entry.encoding);
                return;
            }
            Documents.saveConverted(root.doc, {
                "encoding": entry.encoding,
                "bom": entry.bom
            });
        }
    }
}
