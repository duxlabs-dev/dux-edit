pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common
import qs.DCommon.FileBrowser
import qs.Modules
import qs.Services
import qs.DCommon.Widgets

// The editor's context menu: spelling suggestions for a misspelled word, then the clipboard actions.
AppMenu {
    id: root

    required property var editor

    // {start, end, word} of the misspelling under the click, or null.
    property var misspelling: null
    property var suggestions: []
    property bool loadingSuggestions: false
    property int requestSeq: 0
    property string subMenuKind: ""

    readonly property bool canEdit: !editor.doc.readOnly
    readonly property bool hasSelection: editor.selectionEnd > editor.selectionStart

    // A Popup is not an Item, so it is held by a property and given the menu's parent to show in.
    property DMenu subMenu: AppMenu {
        parent: root.homeParent ?? root.parent

        DMenuItem {
            visible: root.subMenuKind === "lines"
            iconName: "content_copy"
            text: I18n.tr("Duplicate", "editor context menu, duplicate the line or selection")
            enabled: root.canEdit
            onClicked: root.pick(() => root.editor.duplicate())
        }

        DMenuItem {
            visible: root.subMenuKind === "lines"
            iconName: "delete"
            text: I18n.tr("Delete Lines", "editor context menu action")
            enabled: root.canEdit
            onClicked: root.pick(() => root.editor.deleteLines())
        }

        DMenuItem {
            visible: root.subMenuKind === "lines"
            iconName: "arrow_upward"
            text: I18n.tr("Move Up", "editor context menu, move lines up")
            enabled: root.canEdit
            onClicked: root.pick(() => root.editor.moveLinesUp())
        }

        DMenuItem {
            visible: root.subMenuKind === "lines"
            iconName: "arrow_downward"
            text: I18n.tr("Move Down", "editor context menu, move lines down")
            enabled: root.canEdit
            onClicked: root.pick(() => root.editor.moveLinesDown())
        }

        DMenuItem {
            visible: root.subMenuKind === "lines"
            iconName: "format_indent_increase"
            text: I18n.tr("Indent", "editor context menu action")
            enabled: root.canEdit
            onClicked: root.pick(() => root.editor.indent())
        }

        DMenuItem {
            visible: root.subMenuKind === "lines"
            iconName: "format_indent_decrease"
            text: I18n.tr("Unindent", "editor context menu action")
            enabled: root.canEdit
            onClicked: root.pick(() => root.editor.unindent())
        }

        DMenuItem {
            visible: root.subMenuKind === "lines"
            iconName: "merge_type"
            text: I18n.tr("Join Lines", "editor context menu action")
            enabled: root.canEdit
            onClicked: root.pick(() => root.editor.joinLines())
        }

        DMenuItem {
            visible: root.subMenuKind === "lines"
            iconName: "sort_by_alpha"
            text: I18n.tr("Sort Lines", "editor context menu action")
            enabled: root.canEdit && root.hasSelection
            onClicked: root.pick(() => root.editor.sortLines())
        }

        DMenuItem {
            visible: root.subMenuKind === "lines"
            iconName: "horizontal_rule"
            text: I18n.tr("Select Line", "editor context menu action")
            onClicked: root.pick(() => root.editor.selectLine())
        }

        DMenuItem {
            visible: root.subMenuKind === "case"
            text: I18n.tr("UPPER CASE", "editor context menu, change case")
            onClicked: root.pick(() => root.editor.upperCase())
        }

        DMenuItem {
            visible: root.subMenuKind === "case"
            text: I18n.tr("lower case", "editor context menu, change case")
            onClicked: root.pick(() => root.editor.lowerCase())
        }

        DMenuItem {
            visible: root.subMenuKind === "case"
            text: I18n.tr("Title Case", "editor context menu, change case")
            onClicked: root.pick(() => root.editor.titleCase())
        }
    }

    function pick(action) {
        close();
        subMenu.close();
        action();
    }

    function openSub(kind) {
        subMenuKind = kind;
        openSubmenu(subMenu);
    }

    function show(found, x, y) {
        misspelling = found;
        suggestions = [];
        loadingSuggestions = found !== null;
        const seq = ++requestSeq;
        if (found)
            Spell.suggest(found.word, list => {
                if (seq !== root.requestSeq)
                    return;
                root.suggestions = list.slice(0, EditorMetrics.spellSuggestions);
                root.loadingSuggestions = false;
            });
        openAt(x, y);
    }

    function replaceWith(word) {
        close();
        const found = misspelling;
        if (!found || editor.textRange(found.start, found.end) !== found.word)
            return;
        editor.replaceRange(found.start, found.end, word);
    }

    Repeater {
        model: root.misspelling ? root.suggestions : []

        DMenuItem {
            required property string modelData

            text: modelData
            onClicked: root.replaceWith(modelData)
        }
    }

    DMenuItem {
        visible: root.misspelling !== null && root.suggestions.length === 0
        enabled: false
        text: root.loadingSuggestions ? I18n.tr("Looking up suggestions…", "spelling menu, while suggestions load") : I18n.tr("No suggestions", "spelling menu")
    }

    DMenuItem {
        visible: root.misspelling !== null
        iconName: "library_add"
        text: I18n.tr("Add to Dictionary", "spelling menu action")
        onClicked: {
            root.close();
            Spell.add(root.misspelling.word);
            root.editor.respell();
        }
    }

    DMenuItem {
        visible: root.misspelling !== null
        iconName: "visibility_off"
        text: I18n.tr("Ignore", "spelling menu action, for this session")
        onClicked: {
            root.close();
            Spell.ignore(root.misspelling.word);
            root.editor.respell();
        }
    }

    DMenuDivider {
        visible: root.misspelling !== null
    }

    DMenuItem {
        iconName: "undo"
        text: I18n.tr("Undo", "edit menu action")
        enabled: root.editor.canUndo && root.canEdit
        onClicked: root.pick(() => root.editor.undo())
    }

    DMenuItem {
        iconName: "redo"
        text: I18n.tr("Redo", "edit menu action")
        enabled: root.editor.canRedo && root.canEdit
        onClicked: root.pick(() => root.editor.redo())
    }

    DMenuDivider {}

    DMenuItem {
        iconName: "content_cut"
        text: I18n.tr("Cut", "edit menu action")
        enabled: root.hasSelection && root.canEdit
        onClicked: root.pick(() => root.editor.cut())
    }

    DMenuItem {
        iconName: "content_copy"
        text: I18n.tr("Copy", "edit menu action")
        enabled: root.hasSelection
        onClicked: root.pick(() => root.editor.copy())
    }

    DMenuItem {
        iconName: "content_paste"
        text: I18n.tr("Paste", "edit menu action")
        enabled: root.canEdit
        onClicked: root.pick(() => root.editor.paste())
    }

    DMenuItem {
        iconName: "select_all"
        text: I18n.tr("Select All", "edit menu action")
        onClicked: root.pick(() => root.editor.selectAll())
    }

    DMenuDivider {}

    DMenuItem {
        iconName: "format_list_bulleted"
        text: I18n.tr("Lines", "editor context menu, submenu of line actions")
        submenu: true
        onClicked: root.openSub("lines")
    }

    DMenuItem {
        iconName: "match_case"
        text: I18n.tr("Change Case", "editor context menu, submenu")
        submenu: true
        enabled: root.hasSelection && root.canEdit
        onClicked: root.openSub("case")
    }
}
