pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// One list feeds the window's Shortcut items and the settings page, so the two cannot drift.
Singleton {
    id: root

    readonly property var groups: [
        {
            "id": "files",
            "label": I18n.tr("Files", "shortcut group")
        },
        {
            "id": "tabs",
            "label": I18n.tr("Tabs", "shortcut group")
        },
        {
            "id": "edit",
            "label": I18n.tr("Edit", "shortcut group")
        },
        {
            "id": "lines",
            "label": I18n.tr("Lines", "shortcut group")
        },
        {
            "id": "format",
            "label": I18n.tr("Markdown Formatting", "shortcut group")
        },
        {
            "id": "find",
            "label": I18n.tr("Find and Navigate", "shortcut group")
        },
        {
            "id": "view",
            "label": I18n.tr("View", "shortcut group")
        },
        {
            "id": "vim",
            "label": I18n.tr("Vim Normal Mode", "shortcut group")
        }
    ]

    // `keys` are bound and shown, `aliases` are bound only. `unbound` entries are shown only: mostly keys the
    // editor handles itself, which a window Shortcut would take from it. `hidden` entries are bound only.
    // `vim` keys apply in Vim normal mode; `vimOnly` and `plainOnly` entries show only with Vim keys on or off.
    readonly property var entries: [
        {
            "id": "new",
            "group": "files",
            "keys": ["Ctrl+N", "Ctrl+T"],
            "label": I18n.tr("New document", "shortcut description")
        },
        {
            "id": "newWindow",
            "group": "files",
            "keys": ["Ctrl+Shift+N"],
            "label": I18n.tr("New window", "shortcut description")
        },
        {
            "id": "open",
            "group": "files",
            "keys": ["Ctrl+O"],
            "label": I18n.tr("Open files", "shortcut description")
        },
        {
            "id": "save",
            "group": "files",
            "keys": ["Ctrl+S"],
            "label": I18n.tr("Save", "shortcut description")
        },
        {
            "id": "saveAs",
            "group": "files",
            "keys": ["Ctrl+Shift+S"],
            "label": I18n.tr("Save as", "shortcut description")
        },
        {
            "id": "closeWindow",
            "group": "files",
            "keys": ["Ctrl+Q"],
            "label": I18n.tr("Close window", "shortcut description; follows the close behavior setting, so it may keep the editor running in the background")
        },
        {
            "id": "closeTab",
            "group": "tabs",
            "keys": ["Ctrl+W"],
            "aliases": ["Ctrl+F4"],
            "label": I18n.tr("Close tab", "shortcut description")
        },
        {
            "id": "reopenTab",
            "group": "tabs",
            "keys": ["Ctrl+Shift+T"],
            "label": I18n.tr("Reopen closed tab", "shortcut description")
        },
        {
            "id": "nextTab",
            "group": "tabs",
            "keys": ["Ctrl+Tab", "Ctrl+PgDown"],
            "label": I18n.tr("Next tab", "shortcut description"),
            "vim": ["gt"]
        },
        {
            "id": "previousTab",
            "group": "tabs",
            "keys": ["Ctrl+Shift+Tab", "Ctrl+PgUp"],
            "aliases": ["Ctrl+Shift+Backtab"],
            "label": I18n.tr("Previous tab", "shortcut description"),
            "vim": ["gT"]
        },
        {
            "id": "moveTabLeft",
            "group": "tabs",
            "keys": ["Ctrl+Shift+PgUp"],
            "label": I18n.tr("Move tab left", "shortcut description")
        },
        {
            "id": "moveTabRight",
            "group": "tabs",
            "keys": ["Ctrl+Shift+PgDown"],
            "label": I18n.tr("Move tab right", "shortcut description")
        },
        {
            "id": "tabNumbers",
            "group": "tabs",
            "keys": ["Alt+1…8"],
            "unbound": true,
            "label": I18n.tr("Go to tab 1 to 8", "shortcut description")
        },
        {
            "id": "tab1",
            "keys": ["Alt+1"],
            "hidden": true
        },
        {
            "id": "tab2",
            "keys": ["Alt+2"],
            "hidden": true
        },
        {
            "id": "tab3",
            "keys": ["Alt+3"],
            "hidden": true
        },
        {
            "id": "tab4",
            "keys": ["Alt+4"],
            "hidden": true
        },
        {
            "id": "tab5",
            "keys": ["Alt+5"],
            "hidden": true
        },
        {
            "id": "tab6",
            "keys": ["Alt+6"],
            "hidden": true
        },
        {
            "id": "tab7",
            "keys": ["Alt+7"],
            "hidden": true
        },
        {
            "id": "tab8",
            "keys": ["Alt+8"],
            "hidden": true
        },
        {
            "id": "lastTab",
            "group": "tabs",
            "keys": ["Alt+9"],
            "label": I18n.tr("Go to the last tab", "shortcut description")
        },
        {
            "id": "undo",
            "group": "edit",
            "keys": ["Ctrl+Z"],
            "unbound": true,
            "label": I18n.tr("Undo", "shortcut description"),
            "vim": ["u"]
        },
        {
            "id": "redo",
            "group": "edit",
            "keys": ["Ctrl+Shift+Z", "Ctrl+Y"],
            "unbound": true,
            "label": I18n.tr("Redo", "shortcut description"),
            "vim": ["Ctrl+R"]
        },
        {
            "id": "copyAll",
            "group": "edit",
            "keys": ["Ctrl+Shift+C"],
            "label": I18n.tr("Copy the whole document", "shortcut description")
        },
        {
            "id": "overwrite",
            "group": "edit",
            "keys": ["Insert"],
            "unbound": true,
            "label": I18n.tr("Toggle overwrite mode", "shortcut description")
        },
        {
            "id": "smartHome",
            "group": "edit",
            "keys": ["Home"],
            "unbound": true,
            "label": I18n.tr("Go to the first character of the line, then its start", "shortcut description")
        },
        {
            "id": "deleteLine",
            "group": "lines",
            "keys": ["Ctrl+D"],
            "unbound": true,
            "label": I18n.tr("Delete line", "shortcut description"),
            "vim": ["dd"]
        },
        {
            "id": "duplicateLine",
            "group": "lines",
            "keys": ["Ctrl+Alt+D", "Ctrl+Shift+D"],
            "unbound": true,
            "label": I18n.tr("Duplicate line", "shortcut description")
        },
        {
            "id": "moveLinesUp",
            "group": "lines",
            "keys": ["Alt+Up"],
            "unbound": true,
            "label": I18n.tr("Move lines up", "shortcut description")
        },
        {
            "id": "moveLinesDown",
            "group": "lines",
            "keys": ["Alt+Down"],
            "unbound": true,
            "label": I18n.tr("Move lines down", "shortcut description")
        },
        {
            "id": "selectLine",
            "group": "lines",
            "keys": ["Ctrl+L"],
            "unbound": true,
            "label": I18n.tr("Select line", "shortcut description"),
            "vim": ["V"]
        },
        {
            "id": "joinLines",
            "group": "lines",
            "keys": ["Ctrl+J"],
            "unbound": true,
            "label": I18n.tr("Join lines", "shortcut description"),
            "vim": ["J"]
        },
        {
            "id": "formatBold",
            "group": "format",
            "keys": ["Ctrl+B"],
            "unbound": true,
            "label": I18n.tr("Bold", "shortcut description")
        },
        {
            "id": "formatItalic",
            "group": "format",
            "keys": ["Ctrl+I"],
            "unbound": true,
            "label": I18n.tr("Italic", "shortcut description")
        },
        {
            "id": "formatUnderline",
            "group": "format",
            "keys": ["Ctrl+U"],
            "unbound": true,
            "label": I18n.tr("Underline", "shortcut description")
        },
        {
            "id": "formatLink",
            "group": "format",
            "keys": ["Ctrl+K"],
            "unbound": true,
            "label": I18n.tr("Insert a link", "shortcut description")
        },
        {
            "id": "find",
            "group": "find",
            "keys": ["Ctrl+F"],
            "label": I18n.tr("Find", "shortcut description"),
            "vim": ["/"]
        },
        {
            "id": "replace",
            "group": "find",
            "keys": ["Ctrl+H"],
            "label": I18n.tr("Replace", "shortcut description")
        },
        {
            "id": "findNext",
            "group": "find",
            "keys": ["F3"],
            "label": I18n.tr("Find next", "shortcut description"),
            "vim": ["n"]
        },
        {
            "id": "findPrevious",
            "group": "find",
            "keys": ["Shift+F3"],
            "label": I18n.tr("Find previous", "shortcut description"),
            "vim": ["N"]
        },
        {
            "id": "goToLine",
            "group": "find",
            "keys": ["Ctrl+G"],
            "label": I18n.tr("Go to line", "shortcut description")
        },
        {
            "id": "toggleWrap",
            "group": "view",
            "keys": ["Alt+W"],
            "label": I18n.tr("Toggle word wrap for this document", "shortcut description")
        },
        {
            "id": "preview",
            "group": "view",
            "keys": ["Ctrl+P"],
            "label": I18n.tr("Cycle the Markdown preview", "shortcut description")
        },
        {
            "id": "toggleActionBar",
            "group": "view",
            "keys": ["Ctrl+Shift+B"],
            "label": I18n.tr("Show or hide the toolbar", "shortcut description")
        },
        {
            "id": "toggleFormatToolbar",
            "group": "view",
            "keys": ["Ctrl+Alt+B"],
            "label": I18n.tr("Show or hide the formatting toolbar", "shortcut description")
        },
        {
            "id": "fullscreen",
            "group": "view",
            "keys": ["F11"],
            "label": I18n.tr("Full screen", "shortcut description")
        },
        {
            "id": "zoomIn",
            "group": "view",
            "keys": ["Ctrl++"],
            "aliases": ["Ctrl+="],
            "label": I18n.tr("Zoom in", "shortcut description")
        },
        {
            "id": "zoomOut",
            "group": "view",
            "keys": ["Ctrl+-"],
            "label": I18n.tr("Zoom out", "shortcut description")
        },
        {
            "id": "zoomReset",
            "group": "view",
            "keys": ["Ctrl+0"],
            "label": I18n.tr("Reset zoom", "shortcut description")
        },
        {
            "id": "settings",
            "group": "view",
            "keys": ["Ctrl+,"],
            "label": I18n.tr("Settings", "shortcut description")
        },
        {
            "id": "vimNormal",
            "group": "vim",
            "keys": [],
            "vim": ["Esc"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Stop typing and switch to normal mode", "shortcut description, Vim keys")
        },
        {
            "id": "vimInsert",
            "group": "vim",
            "keys": [],
            "vim": ["i", "a", "I", "A"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Type at or after the cursor, or at the line's start or end", "shortcut description, Vim keys")
        },
        {
            "id": "vimOpenLine",
            "group": "vim",
            "keys": [],
            "vim": ["o", "O"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Start a new line below or above and type", "shortcut description, Vim keys")
        },
        {
            "id": "vimMove",
            "group": "vim",
            "keys": [],
            "vim": ["h", "j", "k", "l"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Move left, down, up or right", "shortcut description, Vim keys")
        },
        {
            "id": "vimWords",
            "group": "vim",
            "keys": [],
            "vim": ["w", "b", "e"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Next word, previous word or end of the word", "shortcut description, Vim keys")
        },
        {
            "id": "vimBigWords",
            "group": "vim",
            "keys": [],
            "vim": ["W", "B", "E", "ge"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("The same by blanks only, or back to the end of the word before", "shortcut description, Vim keys")
        },
        {
            "id": "vimLineEdges",
            "group": "vim",
            "keys": [],
            "vim": ["0", "^", "$"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Start, first character or end of the line", "shortcut description, Vim keys")
        },
        {
            "id": "vimDocumentEdges",
            "group": "vim",
            "keys": [],
            "vim": ["gg", "G"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("First or last line, or the line numbered before it", "shortcut description, Vim keys")
        },
        {
            "id": "vimFindCharacter",
            "group": "vim",
            "keys": [],
            "vim": ["f", "t", "F", "T", ";", ","],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("To or up to a character on the line, forward or back; repeat it", "shortcut description, Vim keys")
        },
        {
            "id": "vimParagraphs",
            "group": "vim",
            "keys": [],
            "vim": ["{", "}", "%"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Previous or next blank line, or the matching bracket", "shortcut description, Vim keys")
        },
        {
            "id": "vimHalfPage",
            "group": "vim",
            "keys": [],
            "vim": ["Ctrl+D", "Ctrl+U"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Half a page down or up", "shortcut description, Vim keys")
        },
        {
            "id": "vimScroll",
            "group": "vim",
            "keys": [],
            "vim": ["zz", "zt", "zb"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Scroll the line to the middle, top or bottom", "shortcut description, Vim keys")
        },
        {
            "id": "vimCount",
            "group": "vim",
            "keys": [],
            "vim": ["1-9"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Repeat the next motion or command", "shortcut description, Vim keys")
        },
        {
            "id": "vimOperators",
            "group": "vim",
            "keys": [],
            "vim": ["d", "c", "y", ">", "<"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Delete, change, copy, indent or unindent what the next motion covers, as in dw or c$", "shortcut description, Vim keys")
        },
        {
            "id": "vimObjects",
            "group": "vim",
            "keys": [],
            "vim": ["iw", "aw", "ip", "i(", "i\"", "…"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("After those or in a selection: a word, paragraph, or what brackets or quotes hold; a takes the edges too", "shortcut description, Vim keys")
        },
        {
            "id": "vimRepeat",
            "group": "vim",
            "keys": [],
            "vim": ["."],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Repeat the last change", "shortcut description, Vim keys")
        },
        {
            "id": "vimChangeLine",
            "group": "vim",
            "keys": [],
            "vim": ["cc", "C", "D"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Change the line, or change or delete to its end", "shortcut description, Vim keys")
        },
        {
            "id": "vimDeleteCharacter",
            "group": "vim",
            "keys": [],
            "vim": ["x"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Delete the character", "shortcut description, Vim keys")
        },
        {
            "id": "vimReplace",
            "group": "vim",
            "keys": [],
            "vim": ["s", "r", "~"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Change the character, replace it or switch its case", "shortcut description, Vim keys")
        },
        {
            "id": "vimCase",
            "group": "vim",
            "keys": [],
            "vim": ["gu", "gU", "g~"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Lowercase, uppercase or switch the case of what the next motion covers", "shortcut description, Vim keys")
        },
        {
            "id": "vimCopyLine",
            "group": "vim",
            "keys": [],
            "vim": ["yy"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Copy the line", "shortcut description, Vim keys")
        },
        {
            "id": "vimPaste",
            "group": "vim",
            "keys": [],
            "vim": ["p", "P"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Paste after or before the cursor", "shortcut description, Vim keys")
        },
        {
            "id": "vimRegister",
            "group": "vim",
            "keys": [],
            "vim": ["\"a", "\"_"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Before a command: use register a to z, or keep the clipboard as it is", "shortcut description, Vim keys")
        },
        {
            "id": "vimIndent",
            "group": "vim",
            "keys": [],
            "vim": [">>", "<<"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Indent or unindent the line", "shortcut description, Vim keys")
        },
        {
            "id": "vimSelect",
            "group": "vim",
            "keys": [],
            "vim": ["v"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Select from the cursor; motions extend the selection", "shortcut description, Vim keys")
        },
        {
            "id": "vimSelection",
            "group": "vim",
            "keys": [],
            "vim": ["y", "d", "c", ">", "<"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Copy, delete, change or indent the selection", "shortcut description, Vim keys")
        },
        {
            "id": "vimSearchWord",
            "group": "vim",
            "keys": [],
            "vim": ["*", "#"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Find the word under the cursor, forward or back", "shortcut description, Vim keys")
        },
        {
            "id": "vimCommands",
            "group": "vim",
            "keys": [],
            "vim": [":w", ":q", ":wq", ":q!", ":42"],
            "unbound": true,
            "vimOnly": true,
            "label": I18n.tr("Save, close, save and close, close without saving, or go to a line", "shortcut description, Vim keys")
        }
    ]

    readonly property var bound: entries.filter(entry => !entry.unbound)

    function inGroup(group: string, vimKeys: bool): var {
        return entries.filter(entry => entry.group === group && !entry.hidden && !(vimKeys ? entry.plainOnly === true : entry.vimOnly === true));
    }

    function keysFor(entry: var, vimKeys: bool): var {
        return vimKeys && entry.vim ? entry.keys.concat(entry.vim) : entry.keys;
    }

    function sequences(entry: var): var {
        return entry.keys.concat(entry.aliases ?? []);
    }

    function hint(id: string): string {
        return entries.find(entry => entry.id === id)?.keys[0] ?? "";
    }

    // "Ctrl+Shift+S" to ["Ctrl", "Shift", "S"]; a trailing "+" is the plus key itself.
    function caps(sequence: string): var {
        const parts = sequence.split("+");
        const out = [];
        for (let i = 0; i < parts.length; i++) {
            if (parts[i] !== "") {
                out.push(parts[i]);
                continue;
            }
            if (i === parts.length - 1)
                out.push("+");
        }
        return out;
    }
}
